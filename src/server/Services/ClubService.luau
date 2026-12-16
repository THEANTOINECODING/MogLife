-- Clubs de gym mondiaux (D139, Config/Clubs.luau). Le serveur décide de tout.
-- - Fiche de chaque club dans un DataStore (clé = code du club, CodeLength caractères) : nom, emblème, chef,
--   créateur, membres (identifiant, nom, date d'arrivée). Adhésion et départ par UpdateAsync : jamais plus de
--   MaxMembers, même si deux serveurs écrivent en même temps. Un club vide est marqué supprimé puis effacé.
-- - Sauvegarde du joueur (data.Club) : code de son club, et parts du coffre réclamées cette semaine.
-- - Nom libre : filtré par Roblox à la création (refusé s'il est censuré) et refiltré à chaque chargement de la fiche
--   sur chaque serveur, au nom du créateur (règles Roblox du texte affiché à tous).
-- - Mog du club de la semaine : le Mog des exercices de chaque membre (ExerciseService -> Record) est additionné et
--   envoyé (IncrementAsync) dans un OrderedDataStore propre à la semaine (WeeklyService.WeekIndex). Les fiches et
--   les compteurs des clubs présents sont relus toutes les ReadEvery secondes, avec le classement de la semaine.
-- - Attributs du joueur (vus de tous) : ClubCode, ClubName, ClubIcon, ClubColor (nom sous le surnom, bonus
--   d'équipe dans RewardsService : un membre du même club présent compte comme un ami).
-- Sans accès aux DataStores (Studio sans accès API), les clubs ne marchent pas : le joueur reçoit Club.Error.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Clubs = require(ReplicatedStorage.Shared.Config.Clubs)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)

local STORE_NAME = if RunService:IsStudio() then `{Clubs.StoreName}_Studio` else Clubs.StoreName
local WEEK_NAME = if RunService:IsStudio() then `{Clubs.WeekStoreName}_Studio` else Clubs.WeekStoreName

type Member = { id: number, name: string, at: number }
type Record = {
	code: string,
	name: string,
	icon: number,
	color: number,
	owner: number,
	creator: number,
	members: { Member },
	created: number,
	deleted: boolean?,
}
type Club = {
	record: Record,
	shownName: string, -- nom refiltré sur ce serveur
	weekMog: number, -- Mog du club cette semaine (lu + envoyé par ce serveur depuis)
}
type RankEntry = { code: string, name: string, icon: number, color: number, mog: number }

local DataService
local StatsService
local WeeklyService
local RewardsService

local ClubService = {}

local store: DataStore? = nil
local clubs: { [string]: Club } = {} -- clubs qui ont un membre sur ce serveur (et ceux du classement)
local pending: { [string]: number } = {} -- Mog pas encore envoyé, par club
local ranking: { RankEntry } = {}
local week = 0
local busy: { [Player]: boolean } = {}
local lastAction: { [Player]: number } = {}
local lastCreate: { [Player]: number } = {}
local invites: { [Player]: { code: string, from: Player, expires: number } } = {}
local filtered: { [string]: string } = {} -- nom -> nom filtré

-- ------------------------------------------------------------------ outils

local function notify(player: Player, key: string, args: { [string]: any }?)
	Remotes.Notify:FireClient(player, { key = key, args = args })
end

local function dataOf(player: Player): any
	local data = DataService.Get(player)
	if data and typeof(data.Club) ~= "table" then
		data.Club = { Code = "", ChestWeek = 0, Claimed = {} }
	end
	return data
end

local function codeOf(player: Player): string?
	local data = dataOf(player)
	local code = data and data.Club.Code
	return if typeof(code) == "string" and code ~= "" then code else nil
end

local function weekStore(index: number): OrderedDataStore?
	local ok, result = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, WEEK_NAME, `W{index}`)
	return if ok then result else nil
end

-- Nom saisi : espaces resserrés, longueur en caractères (accents et emojis comptent pour un)
local function cleanName(raw: unknown): string?
	if typeof(raw) ~= "string" or #raw > 200 then
		return nil
	end
	local name = string.gsub(string.gsub(raw, "[%c]", ""), "%s+", " ")
	name = string.match(name, "^%s*(.-)%s*$") or ""
	local length = utf8.len(name)
	if not length or length < Clubs.NameMin or length > Clubs.NameMax then
		return nil
	end
	return name
end

-- Filtre de Roblox (texte affiché à tous) au nom de `userId` ; nil si le filtre ne répond pas. Roblox n'accepte que
-- l'identifiant d'un joueur présent sur ce serveur : si le créateur du club n'est pas là, c'est un joueur présent
-- (celui pour qui on affiche le nom) qui le remplace.
local function filter(text: string, userId: number): string?
	local key = text
	if filtered[key] then
		return filtered[key]
	end
	if not Players:GetPlayerByUserId(userId) then
		local present = Players:GetPlayers()[1]
		if not present then
			return nil
		end
		userId = present.UserId
	end
	local ok, result = pcall(function()
		local object = TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)
		return object:GetNonChatStringForBroadcastAsync()
	end)
	if ok and typeof(result) == "string" then
		filtered[key] = result
		return result
	end
	return nil
end

local function validRecord(value: unknown): boolean
	return typeof(value) == "table"
		and typeof((value :: any).name) == "string"
		and typeof((value :: any).members) == "table"
		and not (value :: any).deleted
end

-- Fiche lue (ou relue) : le nom est refiltré sur ce serveur
local function remember(code: string, record: Record): Club
	local club = clubs[code]
	local shown = filter(record.name, record.creator) or string.rep("#", utf8.len(record.name) or 3)
	if club then
		club.record = record
		club.shownName = shown
	else
		club = { record = record, shownName = shown, weekMog = 0 }
		clubs[code] = club
	end
	return club
end

-- Lit la fiche d'un club. Deuxième valeur : vrai si la lecture a échoué (panne des DataStores) ; on ne sait alors
-- rien de neuf sur le club, et surtout pas qu'il a disparu.
-- fresh : ignore la copie que Roblox garde quelques secondes
local function load(code: string, fresh: boolean?): (Club?, boolean)
	if not store then
		return nil, true
	end
	local options = nil
	if fresh then
		options = Instance.new("DataStoreGetOptions")
		options.UseCache = false
	end
	local ok, value = pcall(store.GetAsync, store, code, options)
	if not ok then
		warn(`[ClubService] Read failed for {code}: {value}`)
		return clubs[code], true
	end
	if not validRecord(value) then
		clubs[code] = nil
		return nil, false
	end
	return remember(code, value :: Record), false
end

local function isMember(record: Record, userId: number): boolean
	for _, member in record.members do
		if member.id == userId then
			return true
		end
	end
	return false
end

-- Le joueur n'est-il vraiment plus dans ce club ? Relu dans le DataStore avant de le dire : la fiche gardée sur ce
-- serveur peut dater d'avant son adhésion (faite sur un autre serveur), et une panne ne retire personne
local function isRemoved(code: string, userId: number): boolean
	local club, failed = load(code, true)
	if failed then
		return false
	end
	return not club or not isMember(club.record, userId)
end

-- Membres de ce club présents sur ce serveur
local function presentMembers(code: string): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if codeOf(player) == code then
			table.insert(list, player)
		end
	end
	return list
end

-- ------------------------------------------------------------------ état envoyé au client

local function chestState(player: Player, club: Club)
	local data = dataOf(player)
	local claimed = if data and data.Club.ChestWeek == week then data.Club.Claimed else {}
	local stage = if data then data.Stage else 1
	local chest = Clubs.Chest
	local base = chest.StageCash[stage] or chest.StageCash[#chest.StageCash]
	local tiers = {}
	for index, mog in chest.Tiers do
		table.insert(tiers, {
			mog = mog,
			cash = math.floor(base * chest.Cash[index]),
			reached = club.weekMog >= mog,
			claimed = claimed[tostring(index)] == true,
		})
	end
	return tiers
end

local function buildState(player: Player)
	local data = dataOf(player)
	local code = codeOf(player)
	local club = code and clubs[code]
	local state: { [string]: any } = {
		stage = if data then data.Stage else 1,
		cash = if data then data.Cash else 0,
		ranking = ranking,
		week = week,
		weekEnds = WeeklyService.WeekEnds(),
	}
	if club then
		local here = {}
		for _, other in Players:GetPlayers() do
			here[other.UserId] = true
		end
		local members = {}
		for _, member in club.record.members do
			table.insert(members, {
				id = member.id,
				name = member.name,
				at = member.at,
				owner = member.id == club.record.owner,
				online = here[member.id] == true,
			})
		end
		table.sort(members, function(a, b)
			if a.owner ~= b.owner then
				return a.owner
			end
			if a.online ~= b.online then
				return a.online
			end
			return a.at < b.at
		end)
		-- Joueurs du serveur sans club : on peut les inviter
		local invitable = {}
		for _, other in Players:GetPlayers() do
			if other ~= player and codeOf(other) == nil and dataOf(other) then
				table.insert(invitable, { id = other.UserId, name = other.DisplayName })
			end
		end
		state.club = {
			code = code,
			name = club.shownName,
			icon = club.record.icon,
			color = club.record.color,
			members = members,
			max = Clubs.MaxMembers,
			mine = club.record.owner == player.UserId,
			weekMog = math.floor(club.weekMog),
			chest = chestState(player, club),
			invitable = invitable,
		}
	end
	return state
end

local function send(player: Player)
	if dataOf(player) then
		Remotes.ClubState:FireClient(player, buildState(player))
	end
end

local function sendClub(code: string)
	for _, member in presentMembers(code) do
		send(member)
	end
end

-- Attributs vus de tous (nom sous le surnom, bonus d'équipe), puis bonus d'équipe de tout le serveur
local function applyAttributes(player: Player)
	local code = codeOf(player)
	local club = code and clubs[code]
	player:SetAttribute("ClubCode", if club then code else nil)
	player:SetAttribute("ClubName", if club then club.shownName else nil)
	player:SetAttribute("ClubIcon", if club then club.record.icon else nil)
	player:SetAttribute("ClubColor", if club then club.record.color else nil)
	for _, other in Players:GetPlayers() do
		RewardsService.RefreshTeamBonus(other)
	end
end

-- Le joueur n'est plus dans ce club (parti, ou retiré d'une fiche relue)
local function clearMembership(player: Player)
	local data = dataOf(player)
	if data then
		data.Club.Code = ""
	end
	applyAttributes(player)
end

-- ------------------------------------------------------------------ actions

local function create(player: Player, payload: any)
	local data = dataOf(player)
	if not data or not store then
		notify(player, "Club.Error")
		return
	end
	if codeOf(player) then
		notify(player, "Club.AlreadyIn")
		return
	end
	if data.Stage < Clubs.MinStage then
		notify(player, "Club.StageLocked")
		return
	end
	if data.Cash < Clubs.CreateCost then
		notify(player, "Club.NotEnoughCash", { cost = Format.Short(Clubs.CreateCost) })
		return
	end
	local icon = typeof(payload) == "table" and payload.icon
	local color = typeof(payload) == "table" and payload.color
	if typeof(icon) ~= "number" or typeof(color) ~= "number" or not Clubs.Icons[icon] or not Clubs.Colors[color] then
		return
	end
	local name = cleanName(typeof(payload) == "table" and payload.name)
	if not name then
		notify(player, "Club.NameLength", { min = Clubs.NameMin, max = Clubs.NameMax })
		return
	end
	if os.clock() - (lastCreate[player] or -math.huge) < Clubs.CreateCooldown then
		notify(player, "Club.Wait")
		return
	end
	lastCreate[player] = os.clock()
	local shown = filter(name, player.UserId)
	if not shown then
		notify(player, "Club.Error")
		return
	end
	if shown ~= name then
		notify(player, "Club.NameRejected")
		return
	end
	-- Le Cash part d'abord (rendu si la création échoue) : jamais de club gratuit
	StatsService.Add(player, "Cash", -Clubs.CreateCost)
	local record: Record = {
		code = "",
		name = name,
		icon = icon :: number,
		color = color :: number,
		owner = player.UserId,
		creator = player.UserId,
		members = { { id = player.UserId, name = player.DisplayName, at = os.time() } },
		created = os.time(),
	}
	local created: string? = nil
	for _ = 1, 6 do
		local chars = {}
		for k = 1, Clubs.CodeLength do
			local index = math.random(#Clubs.CodeAlphabet)
			chars[k] = string.sub(Clubs.CodeAlphabet, index, index)
		end
		local code = table.concat(chars)
		record.code = code
		local taken = false
		local ok = pcall(store.UpdateAsync, store, code, function(old)
			if old ~= nil then
				taken = true
				return nil
			end
			return record
		end)
		if ok and not taken then
			created = code
			break
		elseif not ok then
			break
		end
	end
	if not created or not player.Parent then
		StatsService.Add(player, "Cash", Clubs.CreateCost)
		if player.Parent then
			notify(player, "Club.Error")
		end
		return
	end
	data.Club.Code = created
	remember(created, record)
	applyAttributes(player)
	Analytics.Event(player, "ClubCreated")
	notify(player, "Club.Created", { name = clubs[created].shownName, code = created })
	send(player)
end

local function join(player: Player, rawCode: unknown)
	local data = dataOf(player)
	if not data or not store then
		notify(player, "Club.Error")
		return
	end
	if codeOf(player) then
		notify(player, "Club.AlreadyIn")
		return
	end
	if typeof(rawCode) ~= "string" then
		return
	end
	local code = string.upper(string.gsub(rawCode, "[^%w]", ""))
	if #code ~= Clubs.CodeLength then
		notify(player, "Club.CodeUnknown")
		return
	end
	local outcome = "Error"
	local ok, result = pcall(store.UpdateAsync, store, code, function(old)
		if not validRecord(old) then
			outcome = "Unknown"
			return nil
		end
		if isMember(old, player.UserId) then
			outcome = "Joined"
			return old
		end
		if #old.members >= Clubs.MaxMembers then
			outcome = "Full"
			return nil
		end
		table.insert(old.members, { id = player.UserId, name = player.DisplayName, at = os.time() })
		outcome = "Joined"
		return old
	end)
	if not player.Parent then
		return
	end
	if not ok or outcome == "Error" then
		notify(player, "Club.Error")
		return
	elseif outcome == "Unknown" then
		notify(player, "Club.CodeUnknown")
		return
	elseif outcome == "Full" then
		notify(player, "Club.Full", { max = Clubs.MaxMembers })
		return
	end
	data.Club.Code = code
	local club = remember(code, result :: Record)
	applyAttributes(player)
	Analytics.Event(player, "ClubJoined")
	notify(player, "Club.Joined", { name = club.shownName })
	for _, member in presentMembers(code) do
		if member ~= player then
			notify(member, "Club.MemberJoined", { name = player.DisplayName })
		end
	end
	sendClub(code)
	-- Compteur de la semaine du club (il vient peut-être d'un autre serveur)
	local counter = weekStore(week)
	if counter then
		local okWeek, value = pcall(counter.GetAsync, counter, code)
		if okWeek and typeof(value) == "number" then
			club.weekMog = math.max(club.weekMog, value + (pending[code] or 0))
			sendClub(code)
		end
	end
end

-- Départ (volontaire) : retiré de la fiche ; le plus ancien devient chef ; vide, le club est effacé
local function leave(player: Player)
	local code = codeOf(player)
	if not code or not store then
		return
	end
	local newOwner: Member? = nil
	local emptied = false
	local ok, result = pcall(store.UpdateAsync, store, code, function(old)
		if not validRecord(old) then
			return nil
		end
		local kept = {}
		for _, member in old.members do
			if member.id ~= player.UserId then
				table.insert(kept, member)
			end
		end
		old.members = kept
		if #kept == 0 then
			emptied = true
			old.deleted = true
			return old
		end
		if old.owner == player.UserId then
			table.sort(kept, function(a, b)
				return a.at < b.at
			end)
			old.owner = kept[1].id
			newOwner = kept[1]
		end
		return old
	end)
	if not ok then
		notify(player, "Club.Error")
		return
	end
	local name = if clubs[code] then clubs[code].shownName else code
	clearMembership(player)
	notify(player, "Club.Left", { name = name })
	if emptied then
		pcall(store.RemoveAsync, store, code)
		clubs[code] = nil
	elseif validRecord(result) then
		remember(code, result :: Record)
		for _, member in presentMembers(code) do
			notify(member, "Club.MemberLeft", { name = player.DisplayName })
			if newOwner and newOwner.id == member.UserId then
				notify(member, "Club.NewOwner")
			end
		end
		sendClub(code)
	end
	send(player)
end

local function claim(player: Player, tier: unknown)
	local data = dataOf(player)
	local code = codeOf(player)
	local club = code and clubs[code]
	if not data or not club or typeof(tier) ~= "number" or not Clubs.Chest.Tiers[tier] then
		return
	end
	if data.Club.ChestWeek ~= week then
		data.Club.ChestWeek = week
		data.Club.Claimed = {}
	end
	local key = tostring(tier)
	if data.Club.Claimed[key] or club.weekMog < Clubs.Chest.Tiers[tier] then
		return
	end
	local chest = Clubs.Chest
	local base = chest.StageCash[data.Stage] or chest.StageCash[#chest.StageCash]
	local cash = math.floor(base * chest.Cash[tier])
	data.Club.Claimed[key] = true
	StatsService.Add(player, "Cash", cash)
	Remotes.ClubReward:FireClient(player, { tier = tier, cash = cash })
	send(player)
end

local function invite(player: Player, userId: unknown)
	local code = codeOf(player)
	local club = code and clubs[code]
	if not club or typeof(userId) ~= "number" then
		return
	end
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player or codeOf(target) or not dataOf(target) then
		return
	end
	if #club.record.members >= Clubs.MaxMembers then
		notify(player, "Club.Full", { max = Clubs.MaxMembers })
		return
	end
	invites[target] = { code = code :: string, from = player, expires = os.clock() + Clubs.InviteTime }
	Remotes.ClubInvite:FireClient(target, {
		from = player.DisplayName,
		name = club.shownName,
		icon = club.record.icon,
		color = club.record.color,
		members = #club.record.members,
		max = Clubs.MaxMembers,
		time = Clubs.InviteTime,
	})
	notify(player, "Club.InviteSent", { name = target.DisplayName })
end

local function answer(player: Player, accepted: unknown)
	local pendingInvite = invites[player]
	invites[player] = nil
	if not pendingInvite or os.clock() > pendingInvite.expires then
		return
	end
	if accepted == true then
		join(player, pendingInvite.code)
	elseif pendingInvite.from.Parent then
		notify(pendingInvite.from, "Club.InviteDeclined", { name = player.DisplayName })
	end
end

local ACTIONS: { [string]: (Player, any) -> () } = {
	Get = function(player)
		send(player)
	end,
	Create = create,
	Join = function(player, payload)
		join(player, typeof(payload) == "table" and payload.code)
	end,
	Leave = function(player)
		leave(player)
	end,
	Claim = function(player, payload)
		claim(player, typeof(payload) == "table" and payload.tier)
	end,
	Invite = function(player, payload)
		invite(player, typeof(payload) == "table" and payload.userId)
	end,
	Answer = function(player, payload)
		answer(player, typeof(payload) == "table" and payload.accepted)
	end,
}

local function onAction(player: Player, action: unknown, payload: unknown)
	local handler = typeof(action) == "string" and ACTIONS[action]
	if not handler or busy[player] then
		return
	end
	local now = os.clock()
	if action ~= "Get" and now - (lastAction[player] or -math.huge) < Clubs.ActionCooldown then
		return
	end
	lastAction[player] = now
	busy[player] = true
	local ok, err = pcall(handler, player, payload)
	busy[player] = nil
	if not ok then
		warn(`[ClubService] {action} failed: {err}`)
	end
end

-- ------------------------------------------------------------------ Mog de la semaine

-- Mog gagné à un exercice (ExerciseService, après tous les multiplicateurs)
function ClubService.Record(player: Player, amount: number)
	if typeof(amount) ~= "number" or amount <= 0 or amount ~= amount then
		return
	end
	local code = codeOf(player)
	local club = code and clubs[code]
	if not club then
		return
	end
	pending[code :: string] = (pending[code :: string] or 0) + amount
	club.weekMog += amount
end

local function flush(index: number)
	local counter = weekStore(index)
	if not counter then
		return
	end
	-- Copie : des séries continuent de remplir `pending` pendant les envois
	for code in table.clone(pending) do
		local whole = math.floor(pending[code] or 0)
		if whole >= 1 then
			-- Retiré avant l'envoi (et remis s'il échoue) : deux envois en même temps ne comptent jamais deux fois
			pending[code] -= whole
			local ok, err = pcall(counter.IncrementAsync, counter, code, whole)
			if not ok then
				pending[code] = (pending[code] or 0) + whole
				warn(`[ClubService] Week counter write failed: {err}`)
				return
			end
		end
	end
end

-- Relit les fiches et les compteurs des clubs présents, et le classement de la semaine
local function refresh()
	local counter = weekStore(week)
	local present: { [string]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local code = codeOf(player)
		if code then
			present[code] = true
		end
	end
	for code in present do
		local club = load(code)
		if club and counter then
			local ok, value = pcall(counter.GetAsync, counter, code)
			if ok then
				club.weekMog = (if typeof(value) == "number" then value else 0) + (pending[code] or 0)
			end
		end
		-- Retiré du club ailleurs (club effacé) : on le dit au joueur
		for _, player in presentMembers(code) do
			local known = club and isMember(club.record, player.UserId)
			if not known and isRemoved(code, player.UserId) and codeOf(player) == code then
				clearMembership(player)
				notify(player, "Club.Removed")
			else
				applyAttributes(player)
			end
		end
	end
	-- Classement mondial de la semaine
	if counter then
		local ok, pages = pcall(counter.GetSortedAsync, counter, false, Clubs.RankSize)
		if ok then
			local list = {}
			for _, item in (pages :: DataStorePages):GetCurrentPage() do
				local code = tostring(item.key)
				local club = clubs[code] or load(code)
				if club and typeof(item.value) == "number" and item.value > 0 then
					local mog = if present[code] then math.max(club.weekMog, item.value) else item.value
					table.insert(list, {
						code = code,
						name = club.shownName,
						icon = club.record.icon,
						color = club.record.color,
						mog = math.floor(mog),
					})
				end
			end
			table.sort(list, function(a, b)
				return a.mog > b.mog
			end)
			ranking = list
		end
	end
	-- Les clubs qui ne sont ni présents ni classés sont oubliés
	for code in clubs do
		local ranked = false
		for _, entry in ranking do
			if entry.code == code then
				ranked = true
			end
		end
		if not present[code] and not ranked and (pending[code] or 0) < 1 then
			clubs[code] = nil
			pending[code] = nil
		end
	end
	for _, player in Players:GetPlayers() do
		send(player)
	end
end

-- Studio (DevService) : envoie tout de suite le Mog en attente et relit le classement
function ClubService.DevFlush(): boolean
	flush(week)
	refresh()
	return true
end

local function onLoaded(player: Player)
	local code = codeOf(player)
	if code then
		local club = clubs[code] or load(code)
		local known = club and isMember(club.record, player.UserId)
		if not known and isRemoved(code, player.UserId) and codeOf(player) == code then
			clearMembership(player)
			notify(player, "Club.Removed")
		elseif clubs[code] then
			club = clubs[code]
			applyAttributes(player)
			local counter = weekStore(week)
			if counter then
				local ok, value = pcall(counter.GetAsync, counter, code)
				if ok and typeof(value) == "number" then
					club.weekMog = math.max(club.weekMog, value + (pending[code] or 0))
				end
			end
		end
	end
	send(player)
end

function ClubService.Init(services)
	DataService = services.DataService
	StatsService = services.StatsService
	WeeklyService = services.WeeklyService
	RewardsService = services.RewardsService
end

function ClubService.Start()
	local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
	if ok then
		store = result
	else
		warn(`[ClubService] Clubs disabled: {result}`)
	end
	week = WeeklyService.WeekIndex(os.time())
	Remotes.ClubAction.OnServerEvent:Connect(function(player, action, payload)
		task.spawn(onAction, player, action, payload)
	end)
	DataService.PlayerLoaded:Connect(function(player)
		task.spawn(onLoaded, player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.Get(player) then
			task.spawn(onLoaded, player)
		end
	end
	Players.PlayerAdded:Connect(function()
		-- La liste des joueurs à inviter change
		for _, player in Players:GetPlayers() do
			if codeOf(player) then
				send(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		lastAction[player] = nil
		lastCreate[player] = nil
		invites[player] = nil
		local code = codeOf(player)
		task.defer(function()
			if code then
				sendClub(code)
			end
			for _, other in Players:GetPlayers() do
				RewardsService.RefreshTeamBonus(other)
			end
		end)
	end)
	game:BindToClose(function()
		flush(week)
	end)
	task.spawn(function()
		local sinceFlush, sinceRead = 0, 0
		while true do
			task.wait(5)
			sinceFlush += 5
			sinceRead += 5
			local now = WeeklyService.WeekIndex(os.time())
			if now ~= week then
				-- Nouvelle semaine : ce qui reste part dans l'ancienne, tous les compteurs repartent de 0
				flush(week)
				week = now
				for _, club in clubs do
					club.weekMog = 0
				end
				ranking = {}
				sinceRead = Clubs.ReadEvery
			end
			if sinceFlush >= Clubs.FlushEvery then
				sinceFlush = 0
				flush(week)
			end
			if sinceRead >= Clubs.ReadEvery then
				sinceRead = 0
				refresh()
			end
		end
	end)
end

return ClubService
