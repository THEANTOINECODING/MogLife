-- Zone de saison (D140, Config/Seasons.luau, design/02_MECANIQUES/SAISONS.md) : le village au coin nord-est.
-- - Ouverture : seulement pendant la fenêtre de la saison (UTC). Attributs de Workspace, lus par les clients :
--   SeasonId, SeasonOpen, SeasonOpensAt. Hors saison, le mur de neige (tag "SeasonGate") ferme la porte ; les boss
--   de saison ne peuvent pas être défiés (BossService le vérifie avec IsOpen).
-- - Récompenses (première victoire contre un boss de saison, BossService) : déblocage (data.Unlocks) ou objet de
--   style ; elles restent pour toujours.
-- - Maison de Noël (récompense de Jingles) : chaque maison a son dossier XmasDeco (tools/seasons/christmas.py). Le
--   serveur le range dans ServerStorage et ne le remet dans la maison que si son propriétaire l'a débloquée et l'a
--   laissée allumée (réglage XmasHouse) : visible par tous, rien à charger chez les autres. Attribut XmasHouse de la
--   maison (même condition) et du joueur (déblocage : le réglage apparaît dans sa fenêtre Settings).
-- - Studio : DevCommands « Season » force l'ouverture ("Open"), la fermeture ("Close") ou revient à la date ("Auto").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Seasons = require(ReplicatedStorage.Shared.Config.Seasons)

local GATE_TAG = "SeasonGate"
local PLOT_TAG = "Plot"
local DECO_NAME = "XmasDeco"
local CHECK_EVERY = 30

local DataService
local PlotService
local StyleService
local StatsService

local SeasonService = {}

local stash = Instance.new("Folder")
stash.Name = "SeasonDeco"
stash.Parent = ServerStorage
local decos: { [Instance]: Instance } = {} -- maison -> son dossier XmasDeco

local forced: boolean? = nil -- Studio : ouverture forcée (true / false), nil = selon la date
local open = false

function SeasonService.IsOpen(): boolean
	return open
end

-- Mur de neige de la porte : plein et solide hors saison, absent pendant la saison
local function applyGate(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	if part:GetAttribute("ClosedAlpha") == nil then
		part:SetAttribute("ClosedAlpha", part.Transparency)
	end
	part.Transparency = if open then 1 else part:GetAttribute("ClosedAlpha") :: number
	part.CanCollide = not open
	part.CanQuery = not open
	for _, child in part:GetDescendants() do
		if
			child:IsA("BillboardGui")
			or child:IsA("SurfaceGui")
			or child:IsA("ParticleEmitter")
			or child:IsA("Light")
		then
			child.Enabled = not open
		end
	end
end

local function update()
	local now = os.time()
	local wanted = if forced ~= nil then forced else Seasons.IsOpenAt(now)
	workspace:SetAttribute("SeasonId", Seasons.Current.id)
	workspace:SetAttribute("SeasonOpensAt", Seasons.NextOpening(now))
	if wanted == open and workspace:GetAttribute("SeasonOpen") == open then
		return
	end
	open = wanted
	workspace:SetAttribute("SeasonOpen", open)
	for _, part in CollectionService:GetTagged(GATE_TAG) do
		applyGate(part)
	end
end

-- Range la décoration de chaque maison (une seule fois par maison)
local function stashDeco(plot: Instance)
	if decos[plot] then
		return
	end
	local deco = plot:FindFirstChild(DECO_NAME)
	if deco then
		decos[plot] = deco
		deco.Parent = stash
	end
end

local function showDeco(plot: Instance, on: boolean)
	stashDeco(plot)
	plot:SetAttribute("XmasHouse", if on then true else nil)
	local deco = decos[plot]
	if deco then
		deco.Parent = if on then plot else stash
	end
end

-- Maison de Noël : la décoration de la maison du joueur suit son déblocage et son réglage
function SeasonService.RefreshHouse(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local unlocked = data.Unlocks.XmasHouse == true
	player:SetAttribute("XmasHouse", if unlocked then true else nil)
	local plot = PlotService.GetPlot(player)
	if plot then
		showDeco(plot, unlocked and data.Settings.XmasHouse ~= false)
	end
end

-- Récompense de la première victoire contre un boss de saison (appelée par BossService, une seule fois)
function SeasonService.Reward(player: Player, boss: Seasons.SeasonBoss)
	local data = DataService.Get(player)
	if not data then
		return
	end
	if boss.unlockReward then
		data.Unlocks[boss.unlockReward] = true
	end
	if boss.styleReward then
		data.StyleOwned[boss.styleReward] = true
	end
	for _, itemId in boss.styleBonus or {} do
		data.StyleOwned[itemId] = true
	end
	StatsService.Refresh(player)
	StyleService.Refresh(player)
	if boss.unlockReward == "XmasHouse" then
		-- Allumée d'office : le joueur la découvre en rentrant chez lui
		data.Settings.XmasHouse = true
		SeasonService.RefreshHouse(player)
	end
end

-- Studio (DevService) : "Open", "Close" ou "Auto"
function SeasonService.DevForce(mode: string): boolean
	forced = if mode == "Open" then true elseif mode == "Close" then false else nil
	update()
	return open
end

function SeasonService.Init(services)
	DataService = services.DataService
	PlotService = services.PlotService
	StyleService = services.StyleService
	StatsService = services.StatsService
end

function SeasonService.Start()
	-- Studio : attribut DevSeason de ServerStorage ("Open" / "Close") = ouverture forcée dès le lancement
	local devSeason = ServerStorage:GetAttribute("DevSeason")
	if RunService:IsStudio() and (devSeason == "Open" or devSeason == "Close") then
		forced = devSeason == "Open"
	end
	for _, plot in CollectionService:GetTagged(PLOT_TAG) do
		stashDeco(plot)
	end
	update()
	CollectionService:GetInstanceAddedSignal(GATE_TAG):Connect(applyGate)
	for _, part in CollectionService:GetTagged(GATE_TAG) do
		applyGate(part)
	end
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			update()
		end
	end)
	DataService.PlayerLoaded:Connect(SeasonService.RefreshHouse)
	PlotService.OnAssigned(function(player)
		SeasonService.RefreshHouse(player)
	end)
	PlotService.OnReleased(function(_, plot)
		showDeco(plot, false)
	end)
	for _, player in Players:GetPlayers() do
		SeasonService.RefreshHouse(player)
	end
end

return SeasonService
