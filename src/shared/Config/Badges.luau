-- Badges Roblox (D126) : ils s'affichent sur le profil du joueur, que ses amis voient (design/REVIEW_2026-11-10.md).
-- Numéro 0 = badge pas encore créé : rien n'est donné. Antoine crée chaque badge dans le Creator Hub
-- (Expérience > Associated Items > Badges) et colle ici son numéro.
-- Les badges sont donnés par BadgeAwardService d'après la sauvegarde : un ancien joueur reçoit à sa prochaine
-- connexion les badges de ce qu'il a déjà accompli.

return {
	CheckEvery = 6, -- secondes entre deux vérifications de la sauvegarde de chaque joueur
	MaxTries = 3, -- essais ratés (panne de Roblox, badge désactivé) avant d’attendre la prochaine visite du joueur

	-- Stade atteint (index dans Stages.List -> numéro du badge) : 2 = Gym Rat … 7 = GOD MOGGER
	Stages = {
		GymRat = 2754409780445220,
		Bro = 3105775304491543,
		Alpha = 1115700757352744,
		Chad = 2569466250346366,
		Gigachad = 2843096376638918,
		GodMogger = 2971193636257121,
	},

	-- Boss battu au moins une fois (identifiant du boss -> numéro du badge)
	Bosses = {
		Kevin = 2733798399302911,
		Brayan = 2268179881291724,
		CoachTurbo = 41954178360003,
		NoLegs = 2626579705993431,
		BlockKing = 2136894302522572,
		PumpGod = 2049501876920197,
	},

	-- Boss de Noël battu au moins une fois (D140, data.SeasonBosses) : badges qui restent sur le profil toute l'année
	SeasonBosses = {
		ElfChief = 825137892605592,
		Reindeer = 4398758259797889,
		Santa = 3961697686411706,
	},

	-- Ascension (D139) : cran franchi (index = cran -> numéro du badge), 10 badges à créer
	Ascension = { 3631967648210683, 3255236664309700, 2600108640442597, 2764463905032755, 0, 0, 0, 0, 0, 0 },

	-- Première série notée S (meilleure note d'un exercice ≥ ce score, Balance.Grade)
	FirstS = { id = 408507165739868, score = 95 },
}
