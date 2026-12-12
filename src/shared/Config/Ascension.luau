-- Ascension (D139, design/02_MECANIQUES/RETOUR_ET_FIN_DE_JEU.md §4, choix d'Antoine : « seuils + revanche du Dieu ») :
-- 10 crans au-dessus du GOD MOGGER, sans remise à zéro. Pour passer le cran N : avoir le Mog du seuil Levels[N].Mog
-- ET battre le Dieu du Pump en revanche « Ascension N » au Colisée (même défi au temple).
-- - Chaque cran rend le dieu plus dur : une règle de plus (Levels[N].Changes, cumulées : au cran 5, les règles 1 à 5
--   jouent) et, par cran, plus de vie, des coups plus forts et des pauses plus courtes (PerLevel).
-- - Chaque cran rapporte : cérémonie, titre (Nick.Title.Ascension{N}), aura d'Ascension visible par tous (Aura),
--   badge (Badges.Ascension), Cash (Levels[N].Cash), corps un peu plus grand (Body).
-- - Classement mondial de la place (faces « World » du tableau, MogRushService) : cran d'abord, puis Mog.
-- Une défaite en Ascension ne fait perdre aucun Mog (DefeatMogShare = 0) ❓.
-- ❓ Tous les chiffres sont des hypothèses de départ, à régler pendant l'alpha.

-- Modifications du combat (appliquées par PumpGodService à une copie de Config/PumpGod.luau) :
-- - { Kind = "AddAttack", Round = r, Attack = nom, Weight = poids } : l'attaque rejoint la manche r (une fois en
--   ouverture, pour la découvrir, puis dans le tirage) ;
-- - { Kind = "Add", Path = { ... }, Value = v } : ajoute v au réglage (chemin dans Config/PumpGod.luau) ;
-- - { Kind = "Combo", Chance = c } : après une attaque, chance c (cumulée) qu'il en enchaîne une autre sans pause.
export type Change = {
	Kind: string,
	Round: number?,
	Attack: string?,
	Weight: number?,
	Path: { string }?,
	Value: number?,
	Chance: number?,
}

export type Level = {
	Mog: number, -- Mog nécessaire pour défier le dieu à ce cran
	Cash: number, -- Cash de la victoire
	Changes: { Change }, -- la règle de ce cran (texte : Ascension.Rule.{N})
	Color: Color3, -- couleur du cran (aura, interface)
	Glow: Color3, -- couleur claire (étincelles, lumière)
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Levels: { Level } = {
	{
		Mog = 180_000,
		Cash = 1_500,
		-- Les colonnes tombent dès l'échauffement
		Changes = { { Kind = "AddAttack", Round = 1, Attack = "Columns", Weight = 2 } },
		Color = rgb(255, 236, 170),
		Glow = rgb(255, 250, 225),
	},
	{
		Mog = 260_000,
		Cash = 2_000,
		-- Cinq éclairs au lieu de trois
		Changes = { { Kind = "Add", Path = { "Attacks", "Bolts", "Count" }, Value = 2 } },
		Color = rgb(90, 220, 255),
		Glow = rgb(205, 248, 255),
	},
	{
		Mog = 360_000,
		Cash = 2_500,
		-- Les anneaux du géant arrivent dès la 2e manche
		Changes = { { Kind = "AddAttack", Round = 2, Attack = "Rings", Weight = 2 } },
		Color = rgb(80, 235, 130),
		Glow = rgb(210, 255, 220),
	},
	{
		Mog = 500_000,
		Cash = 3_000,
		-- Il enchaîne parfois deux attaques sans souffler
		Changes = { { Kind = "Combo", Chance = 0.3 } },
		Color = rgb(70, 120, 255),
		Glow = rgb(190, 210, 255),
	},
	{
		Mog = 700_000,
		Cash = 3_500,
		-- Les dalles de mosaïque jaillissent aussi pendant l'Olympe en colère
		Changes = { { Kind = "AddAttack", Round = 3, Attack = "Tiles", Weight = 2 } },
		Color = rgb(170, 80, 255),
		Glow = rgb(230, 200, 255),
	},
	{
		Mog = 970_000,
		Cash = 4_000,
		-- Plus que deux cercles sûrs dans l'orage
		Changes = { { Kind = "Add", Path = { "Attacks", "Storm", "Safe" }, Value = -1 } },
		Color = rgb(255, 90, 200),
		Glow = rgb(255, 210, 240),
	},
	{
		Mog = 1_330_000,
		Cash = 4_500,
		-- Le char de shake traverse l'échauffement
		Changes = { { Kind = "AddAttack", Round = 1, Attack = "Chariot", Weight = 2 } },
		Color = rgb(255, 130, 40),
		Glow = rgb(255, 220, 170),
	},
	{
		Mog = 1_820_000,
		Cash = 5_000,
		-- Le cercle sacré se fait rare
		Changes = {
			{ Kind = "Add", Path = { "Sacred", "First" }, Value = 6 },
			{ Kind = "Add", Path = { "Sacred", "Every" }, Value = 8 },
		},
		Color = rgb(235, 40, 60),
		Glow = rgb(255, 190, 190),
	},
	{
		Mog = 2_520_000,
		Cash = 5_500,
		-- Javelots plus rapides, et il enchaîne encore plus souvent
		Changes = {
			{ Kind = "Add", Path = { "Attacks", "Javelin", "Speed" }, Value = 12 },
			{ Kind = "Combo", Chance = 0.2 },
		},
		Color = rgb(40, 20, 70),
		Glow = rgb(255, 215, 90),
	},
	{
		Mog = 3_500_000,
		Cash = 6_000,
		-- Suplex final plus rapide : anneaux qui se referment plus vite, jauge de lancer plus vive
		Changes = {
			{ Kind = "Add", Path = { "Finale", "Beat", "Lead" }, Value = -0.2 },
			{ Kind = "Add", Path = { "Finale", "Aim", "Period" }, Value = -0.25 },
		},
		Color = rgb(255, 255, 255), -- arc-en-ciel (Aura.Rainbow)
		Glow = rgb(255, 255, 255),
	},
}

return {
	Levels = Levels,
	-- Par cran (multiplié par le numéro du cran) : vie du dieu, dégâts de ses coups, pauses entre ses attaques
	PerLevel = { BossHealth = 0.08, Damage = 0.04, Pause = 0.03 },
	PauseMin = 0.7, -- les pauses ne descendent jamais sous 70 % de celles du combat normal
	ComboPause = 0.35, -- secondes de pause quand il enchaîne (règle « Combo »)
	DefeatMogShare = 0, -- ❓ part du Mog perdue en cas de défaite en Ascension (0 : aucune)

	-- Corps un peu plus grand à chaque cran (skeleton et coque, au dernier stade). Divergence avec le design (+2 % par
	-- cran, plafonné à +15 %) : la plus petite porte fait 8,2 studs de haut ; la tête du GOD MOGGER est à 7,0 studs
	-- (mesuré dans Studio ; 7,2 d'après D116), donc 8,05 à 8,28 avec +15 %. +1,2 % par cran, +12 % au cran 10 : 7,84.
	Body = { PerLevel = 0.012, Max = 0.12 },

	-- Aura d'Ascension (AscensionController), visible par tous, de plus en plus folle :
	-- cran 1+ : anneau au sol et étincelles qui montent ; OrbsFrom+ : orbes qui tournent autour (une de plus par cran) ;
	-- HaloFrom+ : auréole au-dessus de la tête ; SparksFrom+ : petits éclairs ; cran 10 : couleurs arc-en-ciel.
	Aura = {
		MaxDistance = 140, -- au-delà, l'aura d'un autre joueur ne se dessine pas (téléphones)
		RingRadius = 3.4, -- studs (multiplié par RingGrow par cran)
		RingGrow = 0.06,
		RingSpin = 0.6, -- tours par seconde
		Sparks = { Rate = 6, RatePerLevel = 2.5, Lifetime = 1.6, Speed = 4 },
		OrbsFrom = 3,
		OrbRadius = 3.2,
		OrbSize = 0.55,
		OrbSpin = 0.45, -- tours par seconde
		HaloFrom = 6,
		SparksFrom = 8,
		Light = { Range = 10, Brightness = 1.2 },
		RainbowSpeed = 0.15, -- tours de la roue des couleurs par seconde (cran 10)
	},

	-- Cérémonie : délai après la victoire avant la grande annonce (la caméra regarde la constellation)
	CeremonyDelay = 5,

	-- Classement mondial (faces « World » du tableau) : valeur écrite = cran × RankFactor + Mog (Mog < RankFactor).
	-- Les anciennes valeurs (Mog seul) restent valables : cran 0.
	RankFactor = 1_000_000_000_000,
}
