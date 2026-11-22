-- Quêtes du jour et calendrier (D139, design/02_MECANIQUES/RETOUR_ET_FIN_DE_JEU.md).
-- - Quêtes du jour : 3 quêtes par jour UTC, une par groupe, tirées pour CHAQUE joueur (graine = jour + joueur) parmi
--   celles qu'il peut faire à son stade (jamais une machine verrouillée, jamais besoin d'un autre joueur). Chaque quête
--   réussie se réclame (Cash selon le stade) ; les 3 réclamées donnent un aliment boost en réserve. Ce qui est réussi
--   mais pas réclamé est versé le lendemain, jamais perdu.
-- - Calendrier : chaque jour où l'on joue MinutesForDay minutes (le même compteur que le coffre de la semaine) avance
--   d'une case, même avec des jours manqués entre deux (choix d'Antoine : « rien n'est perdu »). Les cases jouées se
--   réclament quand on veut (toutes d'un coup). Après la 30e, un nouveau cycle recommence ; un objet exclusif déjà
--   obtenu est remplacé par du Cash.
-- ❓ Tous les montants et objectifs sont des hypothèses de départ, à régler pendant l'alpha.

export type Quest = {
	id: string, -- clé de texte Daily.Quest.{id}
	stat: string, -- compteur suivi (DailyService.Track) ; "Series." .. exerciseId pour une quête de machine
	target: number?, -- objectif fixe
	targetByStage: { number }?, -- ou objectif selon le stade
	exercise: boolean?, -- quête sur une machine tirée parmi celles débloquées
	minStage: number?, -- stade minimum pour être tirée
}

export type CalendarReward = {
	cash: number?, -- Cash de base (× CalendarStageScale du stade)
	boost: number?, -- nombre d'aliments boost (le meilleur débloqué au stade)
	style: string?, -- objet de style exclusif (Config/Luxury.luau, sans prix)
	repeatCash: number?, -- Cash de base à la place de l'objet aux cycles suivants
}

local function cash(amount: number): CalendarReward
	return { cash = amount }
end
local function boost(count: number): CalendarReward
	return { boost = count }
end

return {
	-- Un groupe = une quête tirée par jour
	Groups = {
		-- S'entraîner
		{
			{ id = "Series", stat = "SeriesDone", target = 4 },
			{ id = "PerfectReps", stat = "PerfectReps", target = 40 },
			{ id = "SeriesAt", stat = "Series", target = 2, exercise = true },
			{ id = "MogEarned", stat = "MogEarned", targetByStage = { 400, 900, 1_800, 3_600, 6_500, 11_000, 12_000 } },
		},
		-- Aider la ville
		{
			{ id = "Helps", stat = "HelpsDone", target = 3 },
			{ id = "FlawlessHelp", stat = "FlawlessHelps", target = 1 },
			{ id = "CityEvent", stat = "CityEvents", target = 1 },
		},
		-- Jouer bien
		{
			{ id = "GradeA", stat = "GradeAPlus", target = 2 },
			{ id = "OnFire", stat = "OnFire", target = 1 },
			{ id = "MasteryXp", stat = "MasteryXp", target = 120 },
		},
	},

	-- Cash d'une quête réclamée, selon le stade (1 = Normie … 7 = GOD MOGGER)
	QuestCash = { 20, 40, 70, 110, 170, 240, 300 },
	-- Les 3 quêtes réclamées : aliments boost en réserve (le meilleur débloqué au stade)
	BonusBoosts = 1,

	-- Calendrier (un jour compte au même seuil que le coffre de la semaine : Weekly.MinutesForDay)
	CalendarStageScale = { 1, 1.6, 2.6, 4, 6, 8.5, 10 },
	Calendar = {
		cash(30),
		boost(1),
		cash(40),
		cash(50),
		boost(1),
		cash(60),
		{ style = "LoyalStreak", repeatCash = 180 }, -- 7 : traînée exclusive
		cash(60),
		boost(1),
		cash(70),
		cash(70),
		boost(2),
		cash(80),
		{ style = "DevotionGlow", repeatCash = 220 }, -- 14 : aura exclusive
		cash(90),
		boost(1),
		cash(90),
		cash(100),
		boost(2),
		cash(110),
		{ style = "CalendarConfetti", repeatCash = 260 }, -- 21 : entrée exclusive
		cash(110),
		boost(1),
		cash(120),
		cash(130),
		boost(2),
		cash(140),
		cash(150),
		boost(3),
		{ style = "LoyalCrown", repeatCash = 400 }, -- 30 : aura exclusive (et le titre Loyal Lifter)
	},
	-- Titres exclusifs selon le nombre de jours joués (Config/Look.luau RewardTitles, data.Unlocks "Calendar{n}")
	TitleDays = { 30, 60, 100 },
}
