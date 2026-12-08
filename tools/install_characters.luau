--[[
	Range les personnages importés depuis Blender (assets/export/characters/MogLife_Characters.fbx,
	ou MogLife_Wardrobe.fbx pour ne réimporter que le style, ou MogLife_Premium.fbx pour ne réimporter que les
	tenues Robux (D125, le plus rapide) ; Accueil > Importer 3D) :
	corps des stades -> ReplicatedStorage.Bodies (<stade>_<Partie>),
	objets de style -> ReplicatedStorage.Style (<stade>__<objet>__<Partie>). Une pièce déjà présente du même
	nom est remplacée (pour réimporter après une modification).
	À coller dans la barre de commande de Studio, en mode édition. Ensuite : Ctrl+S.
	Les dossiers Bodies et Style ne sont pas gérés par Rojo : une reconnexion ne les efface pas.
	La version D71 vérifie les 3 318 pièces de style et la palette avant de remplacer les anciens modèles.
	La version D119 range chaque texture dans une SurfaceAppearance en mode Overlay (teinte de la peau, des yeux...).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- D125 : MogLife_Premium.fbx ne contient que les 8 tenues Robux (import bien plus rapide). Les anciennes pièces de
-- ces tenues sont retirées de ReplicatedStorage.Style avant de ranger les nouvelles ; le reste n'est pas touché.
local PREMIUM_SETS = {
	"CosmicEmperor",
	"GoldenTitan",
	"NeonPhantom",
	"GymDragon",
	"EternalSun",
	"MechaMogger",
	"MarbleStatue",
	"InfernalDemon",
	"SantaSuit", -- D140 : tenue de Swole Santa (récompense du boss), livrée avec les tenues Robux
}
-- D126 : MogLife_Update.fbx = tenues Robux + coupes + barbes (refaites en mèches, pièces _HairShade)
local HAIR_ITEMS = {
	"Banana",
	"Mullet",
	"Mohawk",
	"ShinyBald",
	"Pompadour",
	"Curly",
	"LongHair",
	"Bun",
	"Bob",
	"LumberBeard",
	"Goatee",
	"Handlebar",
	"ChinStrap",
}
-- D128 : hauts à cape en Cash refaits (cape en bandes), livrés aussi dans MogLife_Update.fbx
local CAPE_ITEMS = { "RoyalRumbleTop", "PaperCrownTop" }
-- D140 : bois de renne de Rudolph, livrés aussi dans MogLife_Update.fbx
local XMAS_ITEMS = { "ReindeerAntlers" }
-- Nombre de pièces de style de chaque export (build_style.py du 29/11/2026, D140 : + tenue de Santa et bois de renne)
local EXPECTED = { MogLife_Characters = 8148, MogLife_Wardrobe = 8148, MogLife_Premium = 4438, MogLife_Update = 5194 }
local TOTAL_STYLE = 8148

local imported = workspace:FindFirstChild("MogLife_Update")
	or workspace:FindFirstChild("MogLife_Premium")
	or workspace:FindFirstChild("MogLife_Wardrobe")
	or workspace:FindFirstChild("MogLife_Characters")
if not imported then
	warn(
		"[install_characters] Modèle MogLife_Premium, MogLife_Wardrobe ou MogLife_Characters introuvable dans Workspace."
	)
	return
end
local premiumOnly = imported.Name == "MogLife_Premium" or imported.Name == "MogLife_Update"
local withHair = imported.Name == "MogLife_Update"
local expected = EXPECTED[imported.Name]

local function isPremium(name: string): boolean
	local item = string.split(name, "__")[2]
	if withHair and (table.find(HAIR_ITEMS, item) or table.find(CAPE_ITEMS, item) or table.find(XMAS_ITEMS, item)) then
		return true
	end
	for _, set in PREMIUM_SETS do
		if item == set .. "Top" or item == set .. "Bottom" then
			return true
		end
	end
	return false
end

-- La nouvelle palette contient aussi les couleurs des 20 ensembles. Si Studio perd toutes les textures
-- pendant l'import, ne remplaçons pas les anciens habits texturés par des modèles gris.
local styleTexture = ""
local styleAppearance: SurfaceAppearance? = nil
local styleCount = 0
for _, part in imported:GetDescendants() do
	if part:IsA("MeshPart") and string.find(part.Name, "__", 1, true) then
		styleCount += 1
		if part.TextureID ~= "" then
			styleTexture = part.TextureID
		end
		styleAppearance = styleAppearance or part:FindFirstChildOfClass("SurfaceAppearance")
	end
end
if styleCount ~= expected then
	warn(
		`[install_characters] Import incomplet : {styleCount} pièces de style sur {expected}. Rien n'a été remplacé.`
	)
	return
end
if styleCount > 0 and styleTexture == "" and not styleAppearance then
	warn(
		"[install_characters] Texture des habits absente : réimporter le FBX avec MogLife_Style.png. Rien n'a été remplacé."
	)
	return
end

local function folder(name: string): Folder
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing then
		return existing :: Folder
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = ReplicatedStorage
	return created
end

-- Import parfois en centimètres (tout 100 fois trop grand) : détecté et corrigé
local scale = 1
for _, part in imported:GetDescendants() do
	if part:IsA("MeshPart") and part.Size.Magnitude > 500 then
		scale = 1 / 100
		break
	end
end

-- Anciennes pièces des tenues Robux : retirées (leurs noms changent d'une version à l'autre)
local removed = 0
local styleFolder = ReplicatedStorage:FindFirstChild("Style")
if styleFolder then
	for _, old in styleFolder:GetChildren() do
		if isPremium(old.Name) then
			old:Destroy()
			removed += 1
			if removed % 200 == 0 then
				task.wait()
			end
		end
	end
end

local counts = { Bodies = 0, Style = 0 }
for _, part in imported:GetDescendants() do
	if part:IsA("MeshPart") then
		local target = if string.find(part.Name, "__", 1, true) then "Style" else "Bodies"
		if target == "Style" and part.TextureID == "" and not part:FindFirstChildOfClass("SurfaceAppearance") then
			if styleTexture ~= "" then
				part.TextureID = styleTexture
			elseif styleAppearance then
				styleAppearance:Clone().Parent = part
			end
		end
		local destination = folder(target)
		local old = destination:FindFirstChild(part.Name)
		if old then
			old:Destroy()
		end
		-- D119 : Roblox affiche une TextureID opaque, le voile de l'atlas cachait la couleur choisie (peau noire et
		-- blanche). La texture passe dans une SurfaceAppearance en Overlay : la couleur de la pièce se voit dessous.
		-- Seule la barre de commande peut créer cette texture (un script de jeu n'en a pas le droit).
		if part.TextureID ~= "" and not part:FindFirstChildOfClass("SurfaceAppearance") then
			local appearance = Instance.new("SurfaceAppearance")
			appearance.AlphaMode = Enum.AlphaMode.Overlay
			appearance.ColorMapContent = Content.fromUri(part.TextureID)
			appearance.Parent = part
			part.TextureID = ""
		end
		part.Size *= scale
		part.Anchored = true
		part.CanCollide = false
		-- 06/12/2026 : pièces de style jamais touchées ni visées (soudées au corps) : collision en boîte, moins de
		-- données envoyées à chaque joueur
		if target == "Style" then
			part.CollisionFidelity = Enum.CollisionFidelity.Box
			part.CanTouch = false
			part.CanQuery = false
		end
		part.Parent = destination
		counts[target] += 1
		if (counts.Bodies + counts.Style) % 100 == 0 then
			task.wait()
		end
	end
end
imported:Destroy()

-- D125 : l'importeur de Studio coupe les noms de plus de 50 caractères au milieu (« GodMogger__InfernalDemo...tom__… »).
-- Le nom complet est retrouvé dans StylePieces (à activer via Rojo AVANT ce script) : début et fin identiques.
local repaired, unresolved = 0, 0
local styleTarget = ReplicatedStorage:FindFirstChild("Style")
local okPieces, StylePieces = pcall(function()
	return require(ReplicatedStorage.Shared.Config.StylePieces) :: any
end)
if styleTarget then
	local expectedNames = {}
	if okPieces then
		for body, items in StylePieces do
			for item, pieces in items do
				for piece in pieces do
					table.insert(expectedNames, `{body}__{item}__{piece}`)
				end
			end
		end
	end
	for _, part in styleTarget:GetChildren() do
		local cut = string.find(part.Name, "...", 1, true)
		if cut then
			local head, tail = string.sub(part.Name, 1, cut - 1), string.sub(part.Name, cut + 3)
			local found = nil
			for _, name in expectedNames do
				if #name > 50 and string.sub(name, 1, #head) == head and string.sub(name, -#tail) == tail then
					found = if found then false else name
				end
			end
			if found and not styleTarget:FindFirstChild(found) then
				part.Name = found
				repaired += 1
			else
				unresolved += 1
			end
		end
	end
end
if repaired > 0 then
	print(`[install_characters] {repaired} noms coupés par l'importeur réparés`)
end
if unresolved > 0 then
	warn(
		`[install_characters] {unresolved} noms coupés non réparés : activer StylePieces.pending via Rojo puis relancer`
	)
end
print(
	`[install_characters] {counts.Bodies} pièces de corps et {counts.Style} pièces de style rangées, {removed} anciennes pièces de tenues Robux retirées`
)
if styleFolder then
	print(
		`[install_characters] ReplicatedStorage.Style : {#styleFolder:GetChildren()} pièces (attendu : {TOTAL_STYLE})`
	)
end
if premiumOnly then
	print("[install_characters] Tenues Robux seulement : les autres pièces de style n'ont pas été touchées.")
end
