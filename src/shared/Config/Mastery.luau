-- Maîtrise des exercices (D139, design/02_MECANIQUES/RETOUR_ET_FIN_DE_JEU.md, choix d'Antoine : « style + petit
-- bonus de Mog ») : chaque machine a sa maîtrise, de 0 à 10, gagnée en jouant bien CETTE machine.
-- - XP : par répétition selon la qualité, plus un bonus en fin de série selon la note.
-- - Chaque niveau : +BonusPerLevel de Mog sur cette machine (multiplié comme les autres bonus), une aura de maîtrise
--   sur la machine pendant la série (couleur du rang, visible par tous), une annonce et une pose de victoire.
-- - Titres : au niveau TitleLevels[1] (Emerald) et TitleLevels[2] (Legend) de chaque machine, et un titre quand toutes
--   les machines sont Legend (AllTitle).
-- ❓ Tous les chiffres sont des hypothèses de départ, à régler pendant l'alpha.

export type Rank = {
	id: string, -- clé de texte Mastery.Rank.{id}
	xp: number, -- XP cumulé pour atteindre ce niveau
	color: Color3, -- couleur du rang (interface, aura de la machine)
	glow: Color3, -- couleur claire des étincelles
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Niveaux 1 à 10, dans l'ordre (niveau 0 = pas encore de rang)
local Ranks: { Rank } = {
	{ id = "Bronze", xp = 100, color = rgb(205, 127, 70), glow = rgb(255, 196, 140) },
	{ id = "Silver", xp = 300, color = rgb(190, 200, 215), glow = rgb(240, 245, 255) },
	{ id = "Gold", xp = 600, color = rgb(255, 196, 40), glow = rgb(255, 240, 150) },
	{ id = "Platinum", xp = 1_000, color = rgb(110, 225, 220), glow = rgb(200, 255, 250) },
	{ id = "Emerald", xp = 1_600, color = rgb(40, 200, 100), glow = rgb(160, 255, 190) },
	{ id = "Ruby", xp = 2_500, color = rgb(230, 40, 80), glow = rgb(255, 150, 170) },
	{ id = "Diamond", xp = 3_700, color = rgb(110, 190, 255), glow = rgb(215, 240, 255) },
	{ id = "Obsidian", xp = 5_300, color = rgb(120, 60, 200), glow = rgb(210, 160, 255) },
	{ id = "Cosmic", xp = 7_500, color = rgb(255, 90, 220), glow = rgb(255, 200, 250) },
	{ id = "Legend", xp = 10_500, color = rgb(255, 150, 20), glow = rgb(255, 250, 200) },
}

local Mastery = {
	Ranks = Ranks,
	MaxLevel = #Ranks,

	-- XP de maîtrise par répétition validée par le serveur, selon sa qualité
	RepXp = { Perfect = 3, Good = 2, Miss = 0 },
	-- XP de fin de série, selon la note (MinigameService.Grade) ; rien pour une série arrêtée avant la fin
	GradeXp = { S = 20, A = 12, B = 6, C = 2 },

	-- Bonus de Mog sur la machine : +2 % par niveau (+20 % à Legend)
	BonusPerLevel = 0.02,

	-- Titres exclusifs (Config/Look.luau RewardTitles, débloqués dans data.Unlocks) : `Mastery{exerciseId}{level}`
	TitleLevels = { 5, 10 },
	AllTitle = "MasteryMachine", -- toutes les machines au niveau max

	-- Aura de la machine pendant une série (client) : à partir de ces niveaux, des éléments s'ajoutent
	Aura = {
		RingRadius = 4.2, -- studs autour de la machine
		FlamesLevel = 7, -- Diamond : flammes de la couleur du rang
		BoltsLevel = 10, -- Legend : couronne d'éclairs
		SparkRate = { 4, 24 }, -- étincelles par seconde, du niveau 1 au niveau max
		Fade = 0.5, -- secondes d'apparition et de disparition
	},

	-- Annonce de montée de niveau (client) : après l'écran de fin de série
	LevelUpDelay = 0.6,
}

-- Niveau atteint avec `xp` points (0 à MaxLevel)
function Mastery.LevelFor(xp: number): number
	local level = 0
	for index, rank in Ranks do
		if xp >= rank.xp then
			level = index
		end
	end
	return level
end

-- XP du niveau `level` (début) et du suivant (nil au niveau max)
function Mastery.Bounds(level: number): (number, number?)
	local low = if level > 0 then Ranks[level].xp else 0
	local nextRank = Ranks[level + 1]
	return low, nextRank and nextRank.xp
end

return Mastery
