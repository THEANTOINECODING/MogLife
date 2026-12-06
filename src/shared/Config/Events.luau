-- Événements de ville (validés le 16/10, refaits en D100) : toutes les 9 à 12 minutes environ, un événement pour tout
-- le serveur, annoncé à l'écran. Rien n'est obligatoire : c'est un bonus pour ceux qui sont là. ❓ Récompenses à calibrer.
-- - GoldenDumbbells : des haltères dorés tournent sous des colonnes de lumière dans la ville ; le premier qui en touche
--   un le ramasse. L'un d'eux est un MÉGA haltère (plus gros, rapporte plus).
-- - FreeShakes : des shakes descendent du ciel en parachute sur la place ; un shake gratuit (boost) par joueur.
-- - RunawayPiano : un piano sur pattes court autour de la fontaine et fuit les joueurs ; il se fatigue après avoir
--   sprinté. Il faut le plaquer plusieurs fois : le dernier plaquage gagne, chaque plaqueur reçoit une part.
-- - KevinInvasion (D139) : des clones de Kevin envahissent la place et prennent des poses ridicules ; appuyer sur MOG
--   pendant la pose d'un Kevin proche le souffle au loin. Compteur commun du serveur, puis King Kevin, un Kevin géant
--   à mogger ensemble. Le meilleur moggeur gagne le titre « Kevin Buster ».
-- Cash selon le stade du joueur (index dans Stages.List), pour rester intéressant du début à la fin.
-- Distances en studs, vitesses en studs/s, temps en secondes.

return {
	FirstDelay = 240, -- secondes avant le premier événement d'un serveur
	Interval = { 540, 720 }, -- secondes entre deux événements (au hasard dans cet intervalle)
	Center = Vector3.new(0, 0, 0), -- centre de la ville (la place et sa fontaine)
	EndDelay = 5, -- secondes entre la fin d'un événement réussi (piano arrêté, tout ramassé) et sa clôture
	TouchReach = 10, -- studs : un objet à ramasser ne compte que si le joueur est vraiment à côté (anti-triche)

	GoldenDumbbells = {
		Count = 8,
		Duration = 90,
		Radius = 110, -- studs autour du centre où ils peuvent apparaître (au sol, en plein air)
		CashByStage = { 6, 12, 25, 45, 75, 120, 170 },
		Model = "Furniture_GoldenDumbbell", -- ServerStorage.Props
		Mega = { Count = 1, Scale = 1.8, CashMultiplier = 3 },
		Hover = 1.2, -- hauteur au-dessus du sol (le client le fait tourner et flotter)
	},
	FreeShakes = {
		Duration = 60,
		Boost = "ProteinShake",
		Count = 12, -- shakes largués (un par joueur ; les autres restent pour les suivants)
		Ring = { 16, 40 }, -- ils atterrissent entre ces deux distances du centre (autour de la fontaine)
		DropOver = 18, -- les largages s'étalent sur les premières secondes de l'événement
		FallTime = 6, -- durée de la descente en parachute
		FallHeight = 70,
		LandLate = 1, -- secondes : un shake posé depuis plus longtemps (vu en arrivant) se pose sans bruit
		Model = "ProteinShaker",
		Scale = 1.6,
	},
	KevinInvasion = {
		Duration = 90,
		Model = "Kevin", -- ServerStorage.NpcModels (le vrai modèle à squelette)
		Ring = { 18, 44 }, -- les Kevins se posent entre ces deux distances du centre (autour de la fontaine)
		Spacing = 7, -- studs minimum entre deux Kevins
		OnField = 12, -- Kevins présents en même temps (au plus)
		SpawnStagger = 5, -- secondes pour que la première vague soit toute arrivée
		RespawnDelay = 1.6, -- un Kevin moggé est remplacé après ce délai
		Goal = { Base = 10, PerPlayer = 5, Max = 50 }, -- Kevins à mogger ensemble avant King Kevin
		-- Une pose : le Kevin se prépare (Charge), puis tient sa pose (PoseTime) : c'est là qu'il faut appuyer sur MOG
		PoseEvery = { 2.2, 5 }, -- secondes entre deux poses (au hasard)
		Charge = 0.7,
		PoseTime = 1.5,
		Grace = 0.15, -- tolérance (secondes) avant et après la pose, pour la latence
		MogReach = 16, -- studs : il faut être près du Kevin
		MogCooldown = 0.3, -- secondes entre deux mogs réussis d'un même joueur
		MissCooldown = 0.9, -- MOG en dehors d'une pose : bouton bloqué ce temps-là
		FlyTime = 1.4, -- un Kevin moggé s'envole puis disparaît
		FleeTime = 1.8, -- les petits Kevins s'enfuient quand King Kevin arrive
		CashByStage = { 3, 6, 12, 22, 36, 55, 75 }, -- par Kevin moggé
		King = {
			StartsBefore = 25, -- il arrive au plus tard à cette durée de la fin (plus tôt si le compteur est atteint)
			Scale = 3.2,
			Hp = { Base = 4, PerPlayer = 2 }, -- mogs pour le battre (seul : 6) ; un mog par joueur et par pose
			PoseEvery = { 0.8, 1.6 },
			Charge = 0.55,
			PoseTime = 1.4,
			Reach = 26,
			Stagger = 0.6, -- secondes où il encaisse après un mog
		},
		VictoryCashByStage = { 20, 40, 80, 140, 220, 340, 460 }, -- King Kevin battu : pour chaque participant
		TitleMin = 3, -- Kevins moggés au minimum pour le titre du meilleur moggeur
	},
	RunawayPiano = {
		Duration = 75,
		Model = "UprightPiano",
		Arena = { Inner = 17, Outer = 30 }, -- anneau autour de la fontaine où il court
		Speed = { Trot = 10, Panic = 21, Tired = 3.5 }, -- un joueur marche à 16 et sprinte à 24
		PanicDistance = 18, -- un joueur plus près : il panique et sprinte
		Stamina = 3, -- secondes de sprint avant d'être essoufflé
		TiredTime = 2.2, -- essoufflé : presque immobile, c'est le moment de le plaquer
		TurnRate = 3.4, -- radians par seconde
		Tackles = 3, -- plaquages pour l'arrêter
		StunTime = 1.4, -- sonné après un plaquage
		TackleDistance = 11,
		TackleCooldown = 2, -- secondes avant qu'un même joueur puisse le replaquer
		CashByStage = { 15, 30, 60, 110, 180, 280, 400 },
		HelperShare = 0.35, -- part du gain pour chaque autre plaqueur
	},

	-- 07/12/2026 : ressenti des événements (EventFxController, ImpactFx) : secousses de caméra (studs), flashs
	Feel = {
		ShakeLand = { Distance = 14, Strength = 0.25, Time = 0.25 }, -- un shake atterrit près du joueur
		Pickup = { Flash = 0.12, MegaFlash = 0.3, MegaShake = 0.5, Time = 0.3 }, -- haltère doré ramassé (le sien)
		Tackle = { Shake = 0.6, Flash = 0.15, Time = 0.3 }, -- son propre plaquage du piano
		Stopped = { Distance = 60, Shake = 0.45, Time = 0.5 }, -- piano arrêté, pour tous ceux qui sont près
	},
}
