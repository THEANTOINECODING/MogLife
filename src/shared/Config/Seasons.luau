-- Zone de saison (D140, design/02_MECANIQUES/SAISONS.md) : un village au coin nord-est, à l'opposé du Colisée,
-- remplacé au fil de l'année (Noël, Pâques, été…). Une seule saison est montée dans la carte à la fois
-- (`Current`, dossier world/Map/Season/ généré par tools/build_map.py) ; elle n'est ouverte que pendant sa fenêtre.
-- Boss de saison : défis à côté de la progression (ils ne font pas monter de stade), débloqués par un boss de stade
-- battu (`after`) ; mêmes règles que les boss de stade (Mog demandé, pertes, revanches, D131), avec un mini-jeu propre.
-- Les récompenses gagnées restent pour toujours, même hors saison.
-- ❓ Tous les chiffres sont des hypothèses de départ.

export type SeasonBoss = {
	id: string,
	after: string, -- boss de stade à avoir battu (BossesBeaten) avant de pouvoir le défier
	mogRequired: number,
	minigame: string?, -- Mog-off : mini-jeu propre (src/client/Minigames/) ; nil pour un combat d'arène
	interval: number?,
	skill: { perfect: number, good: number }?,
	firstWinCash: number,
	styleReward: string?, -- objet de style donné à la première victoire (Config/StyleItems.luau)
	unlockReward: string?, -- déblocage donné à la première victoire (data.Unlocks[clé])
	arena: boolean?, -- combat d'arène en direct (Swole Santa, SantaService) au lieu d'un Mog-off
}

export type Season = {
	id: string,
	-- Fenêtre d'ouverture (UTC, chaque année) : du jour `from` (inclus) au jour `to` (inclus) ; si `to` est avant
	-- `from`, la fenêtre passe la nouvelle année (1er décembre → 6 janvier)
	from: { month: number, day: number },
	to: { month: number, day: number },
	bosses: { SeasonBoss },
}

local Christmas: Season = {
	id = "Christmas",
	from = { month = 12, day = 1 },
	to = { month = 1, day = 6 },
	bosses = {
		{
			id = "ElfChief",
			after = "Brayan",
			mogRequired = 2_500,
			minigame = "Snowball",
			interval = 2.1, -- un lancer par répétition (viser, tirer, lâcher)
			skill = { perfect = 0.22, good = 0.5 },
			firstWinCash = 150,
			unlockReward = "XmasHouse",
		},
		{
			id = "Reindeer",
			after = "NoLegs",
			mogRequired = 25_000,
			minigame = "Antlers",
			interval = 2.4, -- un angle à caler par répétition
			skill = { perfect = 0.34, good = 0.48 },
			firstWinCash = 400,
			styleReward = "ReindeerAntlers",
		},
		{
			id = "Santa",
			after = "PumpGod",
			mogRequired = 100_000,
			firstWinCash = 1_500,
			styleReward = "SantaSuitTop", -- la tenue complète (haut + bas) est donnée par SeasonService
			arena = true,
		},
	},
}

local Seasons = {
	Current = Christmas,
	-- Décoration de Noël des maisons (récompense de Jingles) : guirlandes qui clignotent (SeasonController)
	XmasHouse = {
		BlinkEvery = 0.6, -- secondes entre deux changements de couleur des guirlandes
		Colors = {
			Color3.fromRGB(255, 70, 70),
			Color3.fromRGB(80, 230, 110),
			Color3.fromRGB(255, 210, 60),
			Color3.fromRGB(90, 170, 255),
		},
		LightDistance = 120, -- studs : au-delà, les guirlandes d'une maison ne clignotent plus (téléphones)
	},
	-- Neige qui tombe sur le village (SeasonController, zone tag "SeasonSnow")
	Snowfall = {
		Rate = 60, -- flocons par seconde sur toute la zone
		Lifetime = NumberRange.new(9, 12),
		Speed = NumberRange.new(5, 8),
		Size = 0.3,
	},
}

-- Boss de saison de la saison montée (nil si l'id n'en est pas un)
function Seasons.FindBoss(bossId: string): SeasonBoss?
	for _, boss in Seasons.Current.bosses do
		if boss.id == bossId then
			return boss
		end
	end
	return nil
end

local function dayOfYear(month: number, day: number): number
	return month * 100 + day
end

-- La saison montée est-elle ouverte à cette date (secondes UTC) ?
function Seasons.IsOpenAt(time: number): boolean
	local date = os.date("!*t", math.floor(time)) :: any
	local today = dayOfYear(date.month, date.day)
	local season = Seasons.Current
	local from = dayOfYear(season.from.month, season.from.day)
	local to = dayOfYear(season.to.month, season.to.day)
	if from <= to then
		return today >= from and today <= to
	end
	return today >= from or today <= to
end

-- Prochaine ouverture après `time` (secondes UTC, minuit du premier jour)
function Seasons.NextOpening(time: number): number
	local date = os.date("!*t", math.floor(time)) :: any
	local season = Seasons.Current
	local year = date.year
	local opening = os.time({ year = year, month = season.from.month, day = season.from.day, hour = 0 })
	-- os.time lit l'heure locale du serveur : on corrige du décalage UTC
	local offset = os.time(os.date("!*t", opening) :: any) - opening
	opening -= offset
	if opening <= time then
		opening = os.time({ year = year + 1, month = season.from.month, day = season.from.day, hour = 0 }) - offset
	end
	return opening
end

return Seasons
