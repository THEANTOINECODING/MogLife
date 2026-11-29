-- Combat de Swole Santa à la patinoire du village de Noël (D140, design/02_MECANIQUES/SAISONS.md, SantaService) :
-- trois manches d'attaques à esquiver sur la glace, des cloches dorées à toucher pour lui faire mal, puis la finale
-- « Soulever le traîneau » (mini-jeu SleighLift). ❓ Tous les chiffres sont des hypothèses de départ.

return {
	Health = 100, -- vie du joueur pour tout le combat
	IntroTime = 4, -- secondes : Santa saute sur la glace, présentation
	RoundBreak = 3.5, -- secondes entre deux manches (il enrage)
	EndDelay = 6, -- secondes : fin jouée avant de rendre la main
	FieldMargin = 3, -- studs gardés au bord de la piste pour les attaques
	LeaveMargin = 10, -- studs au-delà du bord : le joueur est remis sur la glace
	LeaveDamage = 8,
	Tick = 0.1, -- secondes entre deux contrôles du serveur (cloches, sortie de piste)
	Latency = 0.1, -- secondes : retard accordé au joueur (sa position arrive un peu après sur le serveur)
	HitInvuln = 0.9, -- secondes sans dégâts après un coup reçu
	StartDistance = 14, -- studs : le joueur est posé sur la glace à cette distance du centre, côté trône
	BossInner = 8, -- studs : Santa reste loin du sapin du centre
	HearRange = 150, -- studs : un spectateur plus près que ça entend les sons du combat
	-- Glace glissante (SantaController, chez le combattant) : vitesse de réaction (par seconde) quand on pousse
	-- (Grip) et quand on lâche (Glide) ; sous Stop (part de la vitesse de marche) on est arrêté
	Ice = { Grip = 3, Glide = 1.1, Stop = 0.06, EdgeMargin = 6 },
	Hop = { Chance = 0.55, Time = 1.1, Height = 7 }, -- Santa saute ailleurs sur la piste entre deux attaques

	-- Une manche : vie de Santa, rythme des attaques (secondes entre deux), poids de tirage de chaque attaque
	Rounds = {
		{ BossHealth = 100, Pace = { 2.8, 3.6 }, Attacks = { Gifts = 3, Snowball = 2 } },
		{ BossHealth = 100, Pace = { 2.3, 3.0 }, Attacks = { Gifts = 2, Snowball = 2, Sleigh = 2, Cane = 2 } },
		{
			BossHealth = 125,
			Pace = { 2.0, 2.6 },
			Attacks = { Gifts = 2, Snowball = 1.5, Sleigh = 2, Cane = 2, Blizzard = 1.4 },
		},
	},

	-- Cadeaux qui tombent du ciel : une ombre au sol, autour du joueur
	Gifts = { Count = { 3, 5 }, Radius = 4.2, Lead = 1.35, Spread = 9, Stagger = 0.22, Damage = 16 },
	-- Boule de neige géante qui traverse la piste (une bande, puis la boule)
	Snowball = { Radius = 4.2, Speed = 38, Lead = 1.15, Damage = 20 },
	-- Charge du traîneau : Santa traverse la piste en ligne droite, puis reste étourdi (une cloche apparaît)
	Sleigh = { Width = 8, Speed = 62, Lead = 1.35, Dizzy = 2.6, Damage = 26 },
	-- Sucre d'orge boomerang : aller vers le joueur, puis retour dans Santa
	Cane = { Width = 3.6, Range = 46, OutTime = 0.75, Lead = 0.95, Damage = 15 },
	-- Tempête de neige (manche 3) : toute la piste sauf les cercles des lanternes
	Blizzard = { Safes = 3, SafeRadius = 5.5, Lead = 3.3, Damage = 30 },

	-- Cloches dorées (points faibles) : en toucher une fait mal à Santa
	Bell = { Every = { 4.2, 6 }, Life = 7, Radius = 4, Damage = 25, DizzyBell = true },

	-- Finale « Soulever le traîneau » (Minigames/SleighLift, BossFights/Santa) : Needed paliers réussis (Good ou
	-- Perfect) dans un run de Needed + Spare répétitions ; sinon le traîneau retombe (dégâts) et on recommence plus vite
	Finale = {
		Interval = 1.7, -- secondes par palier
		Needed = 6,
		Spare = 3,
		FallDamage = 14,
		Speedup = 0.85, -- intervalle × Speedup à chaque essai raté
		MinInterval = 1.1,
		TimingScale = 0.9,
		Distance = 12, -- studs du centre : là où le joueur soulève le traîneau (côté trône)
		Restart = 2, -- secondes avant un nouvel essai
	},
}
