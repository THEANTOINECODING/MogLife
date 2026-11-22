-- Maîtrise des exercices (D139, Config/Mastery.luau) : XP de maîtrise par machine (data.Mastery[exerciseId]),
-- gagné à chaque répétition validée et en fin de série selon la note. Le serveur décide de tout ; le client reçoit
-- l'état (MasteryState) et les montées de niveau (MasteryUp).
-- - Bonus de Mog : ExerciseService multiplie le gain de chaque répétition par Multiplier(player, exerciseId).
-- - Niveau de chaque machine publié en attribut du joueur (Mastery{exerciseId}) : tous les clients dessinent l'aura
--   de maîtrise sur la machine pendant sa série.
-- - Titres exclusifs : data.Unlocks[`Mastery{exerciseId}{level}`] et Mastery.AllTitle, annoncés par LookService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Exercises = require(ReplicatedStorage.Shared.Config.Exercises)
local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Throttle = require(script.Parent.Parent.Throttle)
local Analytics = require(script.Parent.Parent.Analytics)

local DataService
local LookService
local SocialService
local DailyService

local MasteryService = {}

local function xpOf(data: any, exerciseId: string): number
	local value = data.Mastery[exerciseId]
	return if typeof(value) == "number" and value == value then value else 0
end

function MasteryService.Xp(player: Player, exerciseId: string): number
	local data = DataService.Get(player)
	return if data then xpOf(data, exerciseId) else 0
end

function MasteryService.Level(player: Player, exerciseId: string): number
	return Mastery.LevelFor(MasteryService.Xp(player, exerciseId))
end

-- Multiplicateur de Mog de cette machine pour ce joueur (1 sans maîtrise, 1 + 10 × 2 % à Legend)
function MasteryService.Multiplier(player: Player, exerciseId: string): number
	return 1 + MasteryService.Level(player, exerciseId) * Mastery.BonusPerLevel
end

-- État complet envoyé au client (fenêtre Mastery, écran de fin de série)
local function buildState(data: any)
	local state = {}
	for exerciseId in Exercises do
		state[exerciseId] = xpOf(data, exerciseId)
	end
	return state
end

local function send(player: Player)
	local data = DataService.Get(player)
	if data then
		Remotes.MasteryState:FireClient(player, buildState(data))
	end
end

-- Attributs visibles par tous (aura sur la machine) et titres débloqués d'après l'XP actuel
local function syncUnlocks(player: Player, data: any)
	local allMax = true
	local changed = false
	for exerciseId in Exercises do
		local level = Mastery.LevelFor(xpOf(data, exerciseId))
		player:SetAttribute(`Mastery{exerciseId}`, level)
		if level < Mastery.MaxLevel then
			allMax = false
		end
		for _, titleLevel in Mastery.TitleLevels do
			local key = `Mastery{exerciseId}{titleLevel}`
			if level >= titleLevel and not data.Unlocks[key] then
				data.Unlocks[key] = true
				changed = true
			end
		end
	end
	if allMax and not data.Unlocks[Mastery.AllTitle] then
		data.Unlocks[Mastery.AllTitle] = true
		changed = true
	end
	if changed then
		LookService.CheckTitles(player)
	end
end

-- Ajoute de l'XP ; annonce chaque niveau franchi (une annonce par niveau, la plus haute en dernier)
local function grant(player: Player, exerciseId: string, amount: number)
	local data = DataService.Get(player)
	if not data or not Exercises[exerciseId] or amount <= 0 then
		return
	end
	local before = xpOf(data, exerciseId)
	local after = before + amount
	data.Mastery[exerciseId] = after
	DailyService.Track(player, "MasteryXp", amount) -- quête du jour (D139)
	local fromLevel, toLevel = Mastery.LevelFor(before), Mastery.LevelFor(after)
	if toLevel > fromLevel then
		syncUnlocks(player, data)
		for level = fromLevel + 1, toLevel do
			Analytics.Event(player, "MasteryLevel", level, exerciseId)
		end
		Remotes.MasteryUp:FireClient(player, {
			exercise = exerciseId,
			level = toLevel,
			bonus = toLevel * Mastery.BonusPerLevel,
			title = if table.find(Mastery.TitleLevels, toLevel) then `Mastery{exerciseId}{toLevel}` else nil,
			allTitle = toLevel == Mastery.MaxLevel and data.Unlocks[Mastery.AllTitle] == true,
		})
		-- Pose de victoire visible par tous, une fois la série finie (SocialService attend qu'il soit libre)
		SocialService.Celebrate(player)
	end
end

-- Une répétition validée par le serveur sur cette machine
function MasteryService.AddRep(player: Player, exerciseId: string, quality: string)
	grant(player, exerciseId, Mastery.RepXp[quality] or 0)
end

-- Fin d'une série : bonus selon la note (série finie et notée), puis résumé pour l'écran de fin de série
-- startXp : XP de la machine au début de la série (pour la barre qui se remplit)
function MasteryService.EndSeries(player: Player, exerciseId: string, startXp: number, grade: string?)
	if grade then
		grant(player, exerciseId, Mastery.GradeXp[grade] or 0)
	end
	local xp = MasteryService.Xp(player, exerciseId)
	send(player)
	return {
		exercise = exerciseId,
		from = startXp,
		to = xp,
		gain = xp - startXp,
	}
end

function MasteryService.Init(services)
	DataService = services.DataService
	LookService = services.LookService
	SocialService = services.SocialService
	DailyService = services.DailyService
end

function MasteryService.Start()
	DataService.PlayerLoaded:Connect(function(player, data)
		syncUnlocks(player, data)
		send(player)
	end)
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		if data then
			syncUnlocks(player, data)
			send(player)
		end
	end
	Remotes.RequestStats.OnServerEvent:Connect(Throttle.Wrap(Balance.RemoteThrottle.RequestStats, send))
end

return MasteryService
