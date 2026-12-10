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

	-- Ressenti (SantaController, ImpactFx) : secousses de caméra (studs de décalage), flashs, voile rouge. Une secousse
	-- « près » se sent à moins de Distance studs du joueur, plus forte au plus près. ScreenFx désactivé : rien.
	Feel = {
		ShakeTime = 0.3, -- secondes d'une secousse
		Hit = 0.9, -- coup reçu (× dégâts / 20, jusqu'à × 1.5)
		HurtVignette = 0.4, -- voile rouge d'un coup reçu (transparence la plus forte)
		BossHit = 0.5, -- coup porté à Santa
		Land = { Distance = 26, Strength = 0.45 }, -- Santa retombe d'un saut
		Intro = { Distance = 60, Strength = 1.1, Flash = 0.25 }, -- son atterrissage sur la glace au début
		Gift = { Distance = 14, Strength = 0.5 },
		Snowball = { Distance = 12, Strength = 0.35 }, -- grondement pendant qu'elle roule
		Sleigh = { Distance = 16, Strength = 0.45 }, -- grondement du traîneau qui passe
		Blizzard = { Strength = 0.8, Time = 0.9, Flash = 0.3 },
		Enrage = { Time = 1.1, Strength = 0.9, Flash = 0.12, Tint = Color3.fromRGB(255, 150, 140), TintTime = 0.9 },
		Flash = { BossHit = 0.2, Bell = 0.16, Win = 0.4, Time = 0.2 },
		WinTint = Color3.fromRGB(255, 230, 170),
		LoseTint = Color3.fromRGB(150, 160, 190),
		LowHealth = 0.3, -- part de vie sous laquelle le bord de l'écran bat en rouge
		Heartbeat = 0.85, -- secondes entre deux battements
		HeartbeatVignette = 0.6,
	},

	-- Une manche : vie de Santa, rythme des attaques (secondes entre deux), poids de tirage de chaque attaque.
	-- D148 (Antoine : « trop d'attaques à la fois ») : une seule attaque en manche 1, puis une nouvelle par manche ;
	-- le sucre d'orge et la tempête sont retirés (leur code reste, pour une autre saison), rythme plus lent.
	Rounds = {
		{ BossHealth = 100, Pace = { 3.0, 3.8 }, Attacks = { Gifts = 1 } },
		{ BossHealth = 100, Pace = { 2.7, 3.4 }, Attacks = { Gifts = 2, Sleigh = 2 } },
		{ BossHealth = 100, Pace = { 2.4, 3.1 }, Attacks = { Gifts = 2, Snowball = 1.5, Sleigh = 2 } },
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
	-- D148 : plus souvent, plus longtemps et plus grosses (Antoine : « on ne sait pas comment le blesser »)
	Bell = { Every = { 3, 4.5 }, Life = 9, Radius = 5, Damage = 25, DizzyBell = true },

	-- Finale « Soulever le traîneau » (Minigames/SleighLift, BossFights/Santa) : Needed paliers réussis (Good ou
	-- Perfect) dans un run de Needed + Spare répétitions ; sinon le traîneau retombe (dégâts) et on recommence plus vite
	Finale = {
		Interval = 1.7, -- secondes par palier
		Needed = 5, -- = Balance.Minigames.SleighLift.Notches
		Spare = 4,
		FallDamage = 14,
		Speedup = 0.85, -- intervalle × Speedup à chaque essai raté
		MinInterval = 1.1,
		TimingScale = 0.9,
		Distance = 12, -- studs du centre : là où le joueur soulève le traîneau (côté trône)
		Restart = 2, -- secondes avant un nouvel essai
	},
}
