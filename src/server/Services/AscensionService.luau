-- Ascension (D139, Config/Ascension.luau) : 10 crans au-dessus du GOD MOGGER, sans remise à zéro.
-- - Next : le prochain cran du joueur et s'il peut le tenter (Dieu du Pump déjà battu, Mog du seuil). BossService s'en
--   sert pour la fenêtre de défi du temple et pour lancer la revanche « Ascension N » (PumpGodService).
-- - Grant : revanche gagnée, le cran est franchi (data.Ascension) : Cash, titre, aura (attribut Ascension du joueur,
--   posé par StatsService), corps un peu plus grand (BodyService), badge (BadgeAwardService), classement mondial
--   (MogRushService), annonce à tout le serveur.
-- Le serveur décide de tout : le cran ne monte que d'un à la fois, et seulement après une victoire au Colisée.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ascension = require(ReplicatedStorage.Shared.Config.Ascension)
local Stages = require(ReplicatedStorage.Shared.Config.Stages)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Analytics = require(script.Parent.Parent.Analytics)

local DataService
local StatsService
local LookService

local AscensionService = {}

export type NextInfo = {
	level: number, -- cran à tenter
	mogRequired: number,
	ready: boolean, -- assez de Mog : la revanche du temple devient « Ascension N »
	max: boolean?, -- tous les crans sont franchis (level = dernier cran)
}

local function levelOf(data: any): number
	local value = data.Ascension
	return if typeof(value) == "number" and value == value
		then math.clamp(math.floor(value), 0, #Ascension.Levels)
		else 0
end

function AscensionService.Level(player: Player): number
	local data = DataService.Get(player)
	return if data then levelOf(data) else 0
end

-- Prochain cran : nil tant que le Dieu du Pump n'est pas battu (le joueur n'est pas encore GOD MOGGER)
function AscensionService.Next(player: Player): NextInfo?
	local data = DataService.Get(player)
	local _, godStage = Stages.FindBoss("PumpGod")
	if not data or not godStage or data.BossesBeaten.PumpGod ~= true or data.Stage <= godStage then
		return nil
	end
	local current = levelOf(data)
	if current >= #Ascension.Levels then
		return { level = current, mogRequired = Ascension.Levels[current].Mog, ready = false, max = true }
	end
	local spec = Ascension.Levels[current + 1]
	return { level = current + 1, mogRequired = spec.Mog, ready = data.Mog >= spec.Mog }
end

-- Revanche « Ascension level » gagnée : le cran est franchi. Renvoie ce qu'il rapporte (écran de victoire), ou nil
-- si ce n'était pas le prochain cran du joueur (rien n'est donné deux fois).
function AscensionService.Grant(player: Player, level: number): { [string]: any }?
	local data = DataService.Get(player)
	local spec = Ascension.Levels[level]
	if not data or not spec or levelOf(data) ~= level - 1 then
		return nil
	end
	data.Ascension = level
	local title = `Ascension{level}`
	data.Unlocks[title] = true
	StatsService.Add(player, "Cash", spec.Cash)
	StatsService.Refresh(player) -- attribut Ascension (aura), corps plus grand, stade affiché
	LookService.CheckTitles(player)
	Analytics.Event(player, "Ascension", level)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Remotes.Notify:FireClient(other, {
				key = "Ascension.Announce",
				args = { name = player.DisplayName, level = level },
			})
		end
	end
	local body = math.min(level * Ascension.Body.PerLevel, Ascension.Body.Max)
	return {
		level = level,
		cash = spec.Cash,
		title = title,
		body = math.round(body * 100),
		max = level >= #Ascension.Levels,
	}
end

function AscensionService.Init(services)
	DataService = services.DataService
	StatsService = services.StatsService
	LookService = services.LookService
end

return AscensionService
