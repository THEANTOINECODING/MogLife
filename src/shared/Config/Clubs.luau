-- Clubs de gym (D139, design/02_MECANIQUES/RETOUR_ET_FIN_DE_JEU.md §5, choix d'Antoine : « mondiaux, nom libre ») :
-- - créer un club (Cash, à partir de MinStage) : nom libre filtré par Roblox (TextService), refiltré à chaque
--   chargement sur chaque serveur ; emblème (icône + couleur) choisi dans les listes ci-dessous ;
-- - rejoindre : invitation d'un membre présent sur le serveur, ou code du club (CodeLength caractères, à donner à un
--   ami d'un autre serveur) ; quitter à tout moment ; le chef parti, le plus ancien membre devient chef ; un club vide
--   est supprimé ;
-- - ensemble : nom du club sous le surnom ; un membre du club présent compte comme un ami pour le bonus d'équipe ;
-- - Mog du club de la semaine (Mog des exercices de tous les membres, tous serveurs) : coffre à 3 paliers (chaque
--   membre réclame sa part) et classement mondial des clubs de la semaine (fenêtre Club).
-- ❓ Tous les chiffres sont des hypothèses de départ, à régler pendant l'alpha.

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

return {
	-- DataStores (ne pas renommer : les clubs et la semaine en cours seraient perdus). Dans Studio : suffixe _Studio.
	StoreName = "Clubs_v1", -- fiche de chaque club (clé = code)
	WeekStoreName = "ClubWeek_v1", -- OrderedDataStore, une portée par semaine : Mog des exercices de chaque club

	CreateCost = 5_000, -- ❓ Cash pour créer un club
	MinStage = 2, -- stade minimum (Gym Rat)
	MaxMembers = 10, -- ❓
	NameMin = 3,
	NameMax = 20,
	CodeLength = 6,
	CodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789", -- sans 0/O ni 1/I (codes dictés à un ami)

	-- Emblème : une icône et une couleur (index enregistrés dans la fiche du club)
	Icons = { "💪", "🗿", "🔥", "⚡", "👑", "🦍", "🏋️", "🥇", "🍗", "🐉", "🦈", "🚀" },
	Colors = {
		rgb(235, 60, 75),
		rgb(255, 150, 30),
		rgb(255, 210, 40),
		rgb(70, 200, 95),
		rgb(40, 185, 210),
		rgb(60, 110, 240),
		rgb(150, 80, 235),
		rgb(235, 80, 190),
	},

	-- Coffre du club de la semaine : paliers de Mog du club ; chaque membre réclame TierCash[palier] × son stade
	Chest = {
		Tiers = { 10_000, 60_000, 250_000 }, -- ❓
		Cash = { 1, 2.5, 5 }, -- multiplicateur de StageCash par palier
		StageCash = { 40, 80, 140, 240, 380, 560, 700 }, -- Cash de base selon le stade du membre (1 à 7) ❓
	},

	FlushEvery = 30, -- secondes entre deux envois du Mog gagné par les membres vers le compteur mondial
	ReadEvery = 60, -- secondes entre deux relectures des fiches des clubs présents et du classement
	RankSize = 10, -- clubs affichés dans le classement de la semaine
	InviteTime = 25, -- secondes pour accepter une invitation
	ActionCooldown = 0.6, -- secondes entre deux demandes d'un joueur (création, adhésion, départ…)
	CreateCooldown = 10, -- secondes entre deux essais de création (le filtre de Roblox est limité)

	-- Nom du club sous le surnom (ClubController) : distance d'affichage (studs)
	TagDistance = 60,
}
