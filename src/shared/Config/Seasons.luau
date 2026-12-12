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
	styleBonus: { string }?, -- objets de style donnés en plus de styleReward (ex. le bas d'une tenue)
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
			mogRequired = 5_600, -- un peu au-dessus de Coach Turbo (5 300) : la maison de Noël se mérite
			minigame = "Snowball",
			interval = 2.1, -- un lancer par répétition (viser, tirer, lâcher)
			skill = { perfect = 0.22, good = 0.5 },
			firstWinCash = 150,
			unlockReward = "XmasHouse",
		},
		{
			id = "Reindeer",
			after = "NoLegs",
			mogRequired = 56_000, -- un peu au-dessus de Block King (50 000)
			minigame = "Antlers",
			interval = 2.4, -- un angle à caler par répétition
			skill = { perfect = 0.34, good = 0.48 },
			firstWinCash = 400,
			styleReward = "ReindeerAntlers",
		},
		{
			id = "Santa",
			after = "PumpGod",
			mogRequired = 170_000, -- au-delà du Dieu du Pump (120 000) : la tenue la plus chère du jeu
			firstWinCash = 1_500,
			styleReward = "SantaSuitTop",
			styleBonus = { "SantaSuitBottom" }, -- la tenue complète : le bas avec le haut
			arena = true,
		},
	},
}

local Seasons = {
	Current = Christmas,
	-- Guirlandes qui clignotent (SeasonController) : maisons de Noël (récompense de Jingles) et ampoules du village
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
	-- Effets du village pendant la saison (src/client/SeasonFx.luau) ; ❓ réglages de départ, à ajuster à l'œil
	Fx = {
		Distance = 320, -- studs : au-delà, les effets d'un objet s'éteignent (téléphones)
		-- Neige : un nuage qui suit la caméra dans la zone (tag "SeasonSnow"), gros flocons doux + fine neige
		Snow = {
			Area = 140, -- côté du nuage (studs)
			Above = 42, -- hauteur du nuage au-dessus de la caméra
			Big = { Rate = 45, Size = 0.55, Speed = NumberRange.new(4, 6), Lifetime = NumberRange.new(9, 11) },
			Small = { Rate = 110, Size = 0.22, Speed = NumberRange.new(6, 9), Lifetime = NumberRange.new(6, 8) },
			Wind = Vector3.new(1.2, 0, 0.6), -- dérive des flocons
		},
		-- Aura du grand sapin (tag "SeasonTreeFx", attributs Height et Radius)
		Tree = {
			SparkRate = 30, -- étincelles dorées qui montent autour du sapin
			SparkSize = 0.7,
			SparkLifetime = NumberRange.new(2.5, 4),
			Rise = 1.6, -- accélération vers le haut des étincelles
			Ribbons = 3, -- traînées lumineuses qui tournent en spirale jusqu'à l'étoile
			RibbonTurns = 0.22, -- tours par seconde
			RibbonClimb = 0.09, -- part de la hauteur montée par seconde
			RingPulse = 1.4, -- secondes par pulsation de l'anneau au sol
			LightRange = 42,
			LightBrightness = NumberRange.new(1.2, 2.4),
			Gold = Color3.fromRGB(255, 210, 110),
			White = Color3.fromRGB(255, 250, 225),
		},
		-- Étoiles (tag "SeasonStar", attribut Size) : scintillement, poussière d'étoile, lumière qui pulse
		Star = {
			TwinkleRate = 2.5,
			DustRate = 10,
			Pulse = 1.1, -- secondes par pulsation
			LightRange = 7, -- multiplié par la taille de l'étoile
			LightBrightness = NumberRange.new(1, 3),
			Color = Color3.fromRGB(255, 226, 120),
		},
		-- Fumée de cheminée (tag "SeasonChimney")
		Smoke = {
			Rate = 3,
			Size = NumberRange.new(1.4, 6),
			Lifetime = NumberRange.new(5, 7),
			Color = Color3.fromRGB(225, 228, 235),
		},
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
