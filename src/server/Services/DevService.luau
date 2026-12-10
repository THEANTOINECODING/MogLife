-- Commandes de test, disponibles UNIQUEMENT dans Roblox Studio (jamais en jeu publié).
-- Utilisées par les tests automatiques (MCP) pour lire ou modifier les données d'un joueur :
--   ServerStorage.DevCommands:Invoke("Get", userId)                 -> copie des données
--   ServerStorage.DevCommands:Invoke("Set", userId, field, value)   -> modifie un champ + resynchronise
--   ServerStorage.DevCommands:Invoke("Pump", userId, exerciseId, quality) -> vérifie les habits gonflés
--   ServerStorage.DevCommands:Invoke("Receipt", userId, productId, purchaseId) -> simule un reçu Robux (D122)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DataService
local StatsService
local BodyService
local StyleService
local HelpService
local BossService
local FurnitureService
local EventService
local DuelService
local WeeklyService
local PumpGodService
local PurchaseService
local ClubService
local SeasonService
local SantaService

local DevService = {}

local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local commands = {
	Get = function(player: Player)
		return deepCopy(DataService.Get(player))
	end,
	Set = function(player: Player, field: string, value: any)
		local data = DataService.Get(player)
		if not data or data[field] == nil then
			return false
		end
		data[field] = deepCopy(value)
		StatsService.Refresh(player)
		StyleService.Refresh(player)
		FurnitureService.Refresh(player)
		return true
	end,
	-- Gonfle un groupe musculaire sans terminer une série, pour vérifier l'ajustement des habits en Studio.
	Pump = function(player: Player, exerciseId: string, quality: string)
		BodyService.Pump(player, exerciseId, quality)
		return true
	end,
	-- Combat du Dieu du Pump au Colisée (tranche 2, D90) : action "Start" ou "Stop"
	-- action : "Start" (value = cran d'Ascension, D139 ; rien = combat normal), "Stop", "Round" (value = manche,
	-- 4 = finale), "Cheer" (value = encouragements simulés), "Win" (victoire immédiate : récompenses, cérémonie)
	-- Zone de saison (D140) : "Open" force l'ouverture, "Close" la fermeture, "Auto" revient à la date
	Season = function(_player: Player, mode: string)
		return SeasonService.DevForce(mode)
	end,
	-- Clubs : compte `amount` Mog d'exercice pour le club du joueur (comme une série), "Flush" envoie tout de suite
	-- le Mog en attente et relit le classement
	Club = function(player: Player, action: string, amount: number?)
		if action == "Flush" then
			return ClubService.DevFlush()
		end
		ClubService.Record(player, amount or 0)
		return true
	end,
	PumpGod = function(player: Player, action: string, value: number?)
		if action == "Stop" then
			PumpGodService.Stop(player)
			return true
		elseif action == "Round" then
			return PumpGodService.DevRound(player, value or 2)
		elseif action == "Cheer" then
			return PumpGodService.DevCheer(value or 20)
		elseif action == "Win" then
			return PumpGodService.DevWin(player)
		end
		return PumpGodService.Begin(player, value)
	end,
	-- Combat de Swole Santa (D140) sans enjeu ni récompense : "Start", "Round" (value = manche, 4 = finale), "Win",
	-- "Lose", "State" (vie, manche, phase)
	-- Offre une tenue (récompense du groupe, D149) sans passer par le groupe
	GiveSet = function(player: Player, setId: string)
		return StyleService.GrantSet(player, setId)
	end,
	Santa = function(player: Player, action: string, value: number?)
		return SantaService.Dev(player, action, value)
	end,
	-- Simule le déclenchement du prompt d'un habitant (les prompts ne marchent pas si Studio est réduit)
	StartHelp = function(player: Player, helpId: string)
		HelpService.StartHelp(player, helpId)
		return true
	end,
	-- Lance un événement de ville tout de suite (kind : GoldenDumbbells, FreeShakes, RunawayPiano, KevinInvasion)
	StartEvent = function(_player: Player, kind: string)
		EventService.Stop()
		return EventService.Run(kind)
	end,
	-- Plaque le piano fugueur (même chemin que son bouton ; le joueur doit être à portée)
	TacklePiano = function(player: Player)
		EventService.Tackle(player)
		return true
	end,
	-- Duel d'entraînement contre un mannequin (teste le bras de fer seul) ; perfect / good : sa précision (0 à 1)
	DuelBot = function(player: Player, perfect: number?, good: number?)
		local skill = if perfect then { perfect = perfect, good = good or 0 } else nil
		return DuelService.StartBotDuel(player, skill)
	end,
	-- Ajoute à un compteur des défis de la semaine
	WeeklyTrack = function(player: Player, stat: string, amount: number?)
		WeeklyService.Track(player, stat, amount)
		return true
	end,
	-- Simule le prompt d'un boss (affiche la fenêtre de défi)
	ShowChallenge = function(player: Player, bossId: string)
		BossService.ShowChallenge(player, bossId)
		return true
	end,
	-- Simule un reçu Robux confirmé par Roblox (rien n'est payé) ; renvoie la décision (Enum.ProductPurchaseDecision)
	Receipt = function(player: Player, productId: number, purchaseId: string)
		return PurchaseService.HandleReceipt({
			PlayerId = player.UserId,
			ProductId = productId,
			PurchaseId = purchaseId,
			CurrencySpent = 0,
		})
	end,
	-- Propose de passer le boss du stade, comme après une défaite
	OfferBossWin = function(player: Player, bossId: string)
		PurchaseService.OfferBossWin(player, bossId)
		return true
	end,
}

function DevService.Init(services)
	DataService = services.DataService
	StatsService = services.StatsService
	BodyService = services.BodyService
	StyleService = services.StyleService
	HelpService = services.HelpService
	BossService = services.BossService
	FurnitureService = services.FurnitureService
	EventService = services.EventService
	DuelService = services.DuelService
	WeeklyService = services.WeeklyService
	PumpGodService = services.PumpGodService
	PurchaseService = services.PurchaseService
	ClubService = services.ClubService
	SeasonService = services.SeasonService
	SantaService = services.SantaService
end

function DevService.Start()
	if not RunService:IsStudio() then
		return
	end
	local bindable = Instance.new("BindableFunction")
	bindable.Name = "DevCommands"
	bindable.OnInvoke = function(command: string, userId: number, ...)
		local player = Players:GetPlayerByUserId(userId)
		local handler = commands[command]
		if not player or not handler then
			return nil
		end
		return handler(player, ...)
	end
	bindable.Parent = ServerStorage
end

return DevService
