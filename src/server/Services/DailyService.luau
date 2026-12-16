-- Quêtes du jour et calendrier (D139, Config/Daily.luau). Le serveur décide de tout ; le client n'envoie que
-- « réclamer telle quête / le bonus / le calendrier » (DailyClaim) et reçoit l'état (DailyState).
-- - Quêtes : 3 par jour UTC, tirées pour chaque joueur (graine = jour + UserId) parmi celles de son stade. Suivies par
--   DailyService.Track (appelé par WeeklyService.Track pour les compteurs communs, et directement pour les autres).
-- - Changement de jour : ce qui était réussi mais pas réclamé est versé (Cash, aliments), jamais perdu.
-- - Calendrier : WeeklyService appelle DayPlayed quand le joueur a joué ses minutes du jour ; chaque jour joué ajoute
--   une case à réclamer, sans jamais rien retirer pour un jour manqué.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Daily = require(ReplicatedStorage.Shared.Config.Daily)
local Exercises = require(ReplicatedStorage.Shared.Config.Exercises)
local StyleItems = require(ReplicatedStorage.Shared.Config.StyleItems)
local Weekly = require(ReplicatedStorage.Shared.Config.Weekly)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Throttle = require(script.Parent.Parent.Throttle)
local Analytics = require(script.Parent.Parent.Analytics)

local DAY = 86_400
local CYCLE = #Daily.Calendar

local DataService
local StatsService
local BoostService
local LookService
local StyleService

local lastClaim: { [Player]: number } = {}
local pendingSend: { [Player]: boolean } = {}

local DailyService = {}

type QuestDef = Daily.Quest

local function today(): number
	return os.time() // DAY
end

local function byStage(list: { number }, stage: number): number
	return list[math.clamp(stage, 1, #list)]
end

local function findQuest(id: string): QuestDef?
	for _, group in Daily.Groups do
		for _, quest in group do
			if quest.id == id then
				return quest
			end
		end
	end
	return nil
end

-- Sauvegarde du joueur, complétée si besoin (anciennes sauvegardes : Reconcile ajoute déjà le champ)
local function dailyOf(data: any): any
	local daily = data.Daily
	daily.Quests = daily.Quests or {}
	daily.Progress = daily.Progress or {}
	daily.Claimed = daily.Claimed or {}
	-- Listes toujours pleines : un tableau à trous (seule la 3e quête commencée) est mal gardé par les DataStores
	for index in daily.Quests do
		daily.Progress[index] = tonumber(daily.Progress[index]) or 0
		daily.Claimed[index] = daily.Claimed[index] == true
	end
	return daily
end

-- Une quête tirée : { id, exercise?, target } (l'objectif est figé au tirage)
local function targetOf(quest: QuestDef, stage: number): number
	return if quest.targetByStage then byStage(quest.targetByStage, stage) else quest.target or 1
end

-- Les 3 quêtes du jour, une par groupe, parmi celles possibles à ce stade
local function pick(player: Player, stage: number, day: number): { any }
	local rng = Random.new(day * 7919 + player.UserId % 1_000_003)
	local unlocked = {}
	for exerciseId, exercise in Exercises do
		if exercise.requiredStage <= stage then
			table.insert(unlocked, exerciseId)
		end
	end
	table.sort(unlocked)
	local picked = {}
	for _, group in Daily.Groups do
		local options = {}
		for _, quest in group do
			if (quest.minStage or 1) <= stage and (not quest.exercise or #unlocked > 0) then
				table.insert(options, quest)
			end
		end
		if #options > 0 then
			local quest = options[rng:NextInteger(1, #options)]
			table.insert(picked, {
				id = quest.id,
				exercise = if quest.exercise then unlocked[rng:NextInteger(1, #unlocked)] else nil,
				target = targetOf(quest, stage),
			})
		end
	end
	return picked
end

local function statOf(entry: any): string
	local quest = findQuest(entry.id)
	if not quest then
		return ""
	end
	return if entry.exercise then `{quest.stat}.{entry.exercise}` else quest.stat
end

local function isDone(daily: any, index: number): boolean
	local entry = daily.Quests[index]
	return entry ~= nil and (daily.Progress[index] or 0) >= entry.target
end

local function allClaimed(daily: any): boolean
	if #daily.Quests == 0 then
		return false
	end
	for index in daily.Quests do
		if not daily.Claimed[index] then
			return false
		end
	end
	return true
end

local function notify(player: Player, key: string, args: { [string]: any }?)
	Remotes.Notify:FireClient(player, { key = key, args = args })
end

-- ------------------------------------------------------------------ calendrier

-- Récompense de la case `day` (1, 2, 3… jours joués au total) pour ce joueur
local function calendarReward(data: any, day: number): { kind: string, amount: number, item: string? }
	local entry = Daily.Calendar[(day - 1) % CYCLE + 1]
	local scale = byStage(Daily.CalendarStageScale, data.Stage)
	if entry.style then
		local owned = data.StyleOwned[entry.style] == true or not StyleItems[entry.style]
		if not owned then
			return { kind = "Style", amount = 1, item = entry.style }
		end
		return { kind = "Cash", amount = math.floor((entry.repeatCash or 0) * scale + 0.5) }
	end
	if entry.boost then
		return { kind = "Boost", amount = entry.boost, item = BoostService.BestUnlocked(data.Stage) }
	end
	return { kind = "Cash", amount = math.floor((entry.cash or 0) * scale + 0.5) }
end

local function grantReward(player: Player, data: any, reward: { kind: string, amount: number, item: string? })
	if reward.kind == "Cash" and reward.amount > 0 then
		StatsService.Add(player, "Cash", reward.amount)
	elseif reward.kind == "Boost" and reward.item then
		BoostService.GiveStock(player, reward.item, reward.amount)
	elseif reward.kind == "Style" and reward.item then
		data.StyleOwned[reward.item] = true
	end
end

-- Titres des jours joués (30, 60, 100)
local function checkCalendarTitles(player: Player, data: any)
	local changed = false
	for _, days in Daily.TitleDays do
		local key = `Calendar{days}`
		if data.Daily.ClaimedDays >= days and not data.Unlocks[key] then
			data.Unlocks[key] = true
			changed = true
		end
	end
	if changed then
		LookService.CheckTitles(player)
	end
end

-- ------------------------------------------------------------------ état envoyé au client

local function buildState(data: any)
	local daily = dailyOf(data)
	local quests = {}
	for index, entry in daily.Quests do
		table.insert(quests, {
			id = entry.id,
			exercise = entry.exercise,
			target = entry.target,
			progress = math.min(daily.Progress[index] or 0, entry.target),
			claimed = daily.Claimed[index] == true,
			cash = byStage(Daily.QuestCash, data.Stage),
		})
	end
	-- Le cycle montré est celui de la prochaine case à réclamer
	local claimed, played = daily.ClaimedDays, daily.Played
	local base = (claimed // CYCLE) * CYCLE
	local cells = {}
	for offset = 1, CYCLE do
		local day = base + offset
		local reward = calendarReward(data, day)
		cells[offset] = {
			kind = reward.kind,
			amount = reward.amount,
			item = reward.item,
			special = Daily.Calendar[offset].style ~= nil,
		}
	end
	return {
		now = os.time(),
		endsAt = (daily.Day + 1) * DAY,
		quests = quests,
		bonus = {
			boost = BoostService.BestUnlocked(data.Stage),
			count = Daily.BonusBoosts,
			claimed = daily.Bonus,
			ready = allClaimed(daily) and not daily.Bonus,
		},
		calendar = {
			cycle = claimed // CYCLE + 1,
			base = base,
			claimed = claimed,
			played = played,
			pending = math.max(played - claimed, 0),
			cells = cells,
			playedToday = daily.LastPlayedDay == today(),
			minutes = Weekly.MinutesForDay,
		},
	}
end

local function send(player: Player)
	local data = DataService.Get(player)
	if data then
		Remotes.DailyState:FireClient(player, buildState(data))
	end
end

local function refresh(player: Player)
	if pendingSend[player] then
		return
	end
	pendingSend[player] = true
	task.delay(0.5, function()
		pendingSend[player] = nil
		if player.Parent then
			send(player)
		end
	end)
end

-- ------------------------------------------------------------------ changement de jour

local function rollover(player: Player, data: any)
	local daily = dailyOf(data)
	local day = today()
	if daily.Day == day then
		return
	end
	-- Ce qui était gagné hier mais pas réclamé est versé
	if daily.Day > 0 then
		local owedCash, everyDone = 0, #daily.Quests > 0
		for index in daily.Quests do
			if isDone(daily, index) then
				if not daily.Claimed[index] then
					owedCash += byStage(Daily.QuestCash, data.Stage)
				end
			else
				everyDone = false
			end
		end
		if owedCash > 0 then
			StatsService.Add(player, "Cash", owedCash)
		end
		local owedBoost = everyDone and not daily.Bonus
		if owedBoost then
			BoostService.GiveStock(player, BoostService.BestUnlocked(data.Stage), Daily.BonusBoosts)
		end
		if owedCash > 0 or owedBoost then
			notify(player, if owedCash > 0 then "Daily.Carried" else "Daily.CarriedBoost", { cash = owedCash })
		end
	end
	daily.Day = day
	daily.Quests = pick(player, data.Stage, day)
	daily.Progress = {}
	daily.Claimed = {}
	dailyOf(data)
	daily.Bonus = false
end

-- ------------------------------------------------------------------ suivi

-- Ajoute `amount` au compteur `stat` des quêtes du jour (quête de machine : stat = "Series.Curl"…)
function DailyService.Track(player: Player, stat: string, amount: number?)
	local data = DataService.Get(player)
	if not data then
		return
	end
	rollover(player, data)
	local daily = data.Daily
	local changed = false
	for index, entry in daily.Quests do
		if statOf(entry) == stat and not isDone(daily, index) then
			daily.Progress[index] = math.min((daily.Progress[index] or 0) + (amount or 1), entry.target)
			changed = true
			if isDone(daily, index) then
				notify(player, "Daily.QuestDone", { quest = { key = `Daily.Short.{entry.id}` } })
			end
		end
	end
	if changed then
		refresh(player)
	end
end

-- Le joueur a joué ses minutes du jour (WeeklyService) : une case de plus au calendrier
function DailyService.DayPlayed(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	rollover(player, data)
	local daily = data.Daily
	local day = today()
	if daily.LastPlayedDay == day then
		return
	end
	daily.LastPlayedDay = day
	daily.Played += 1
	notify(player, "Calendar.DayReady", { day = daily.Played })
	send(player)
end

-- ------------------------------------------------------------------ réclamer

local function onClaim(player: Player, what: unknown, index: unknown)
	local data = DataService.Get(player)
	local clock = os.clock()
	if not data or typeof(what) ~= "string" or clock - (lastClaim[player] or 0) < 0.3 then
		return
	end
	lastClaim[player] = clock
	rollover(player, data)
	local daily = data.Daily
	if what == "Quest" then
		if typeof(index) ~= "number" or index % 1 ~= 0 or daily.Quests[index] == nil then
			return
		end
		if daily.Claimed[index] or not isDone(daily, index) then
			return
		end
		daily.Claimed[index] = true
		local cash = byStage(Daily.QuestCash, data.Stage)
		StatsService.Add(player, "Cash", cash)
		Analytics.Event(player, "DailyQuest", cash, daily.Quests[index].id)
		Remotes.DailyReward:FireClient(player, { kind = "Quest", rewards = { { kind = "Cash", amount = cash } } })
	elseif what == "Bonus" then
		if daily.Bonus or not allClaimed(daily) then
			return
		end
		daily.Bonus = true
		local boostId = BoostService.BestUnlocked(data.Stage)
		BoostService.GiveStock(player, boostId, Daily.BonusBoosts)
		Analytics.Event(player, "DailyBonus", Daily.BonusBoosts, boostId)
		Remotes.DailyReward:FireClient(player, {
			kind = "Bonus",
			rewards = { { kind = "Boost", amount = Daily.BonusBoosts, item = boostId } },
		})
	elseif what == "Calendar" then
		local pending = daily.Played - daily.ClaimedDays
		if pending <= 0 then
			return
		end
		-- Toutes les cases jouées d'un coup (une absence ne fait rien perdre : elles attendent)
		local rewards = {}
		for day = daily.ClaimedDays + 1, daily.Played do
			local reward = calendarReward(data, day)
			grantReward(player, data, reward)
			table.insert(rewards, { kind = reward.kind, amount = reward.amount, item = reward.item, day = day })
			Analytics.Event(player, "CalendarDay", day, reward.item or reward.kind)
		end
		daily.ClaimedDays = daily.Played
		checkCalendarTitles(player, data)
		Remotes.DailyReward:FireClient(player, { kind = "Calendar", rewards = rewards })
		for _, reward in rewards do
			if reward.kind == "Style" then
				-- Le nouvel objet apparaît tout de suite dans la garde-robe
				StyleService.Refresh(player)
				break
			end
		end
	else
		return
	end
	send(player)
end

function DailyService.Init(services)
	DataService = services.DataService
	StatsService = services.StatsService
	BoostService = services.BoostService
	LookService = services.LookService
	StyleService = services.StyleService
end

function DailyService.Start()
	DataService.PlayerLoaded:Connect(function(player, data)
		rollover(player, data)
		checkCalendarTitles(player, data)
		send(player)
	end)
	Remotes.DailyClaim.OnServerEvent:Connect(onClaim)
	Remotes.RequestStats.OnServerEvent:Connect(Throttle.Wrap(Balance.RemoteThrottle.RequestStats, send))
	-- Minuit UTC passe pendant que le joueur joue : nouvelles quêtes
	task.spawn(function()
		while true do
			task.wait(30)
			for _, player in Players:GetPlayers() do
				local data = DataService.Get(player)
				if data and data.Daily.Day ~= today() then
					rollover(player, data)
					send(player)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastClaim[player] = nil
		pendingSend[player] = nil
	end)
end

return DailyService
