--[[
	Range les têtes féminines et les coupes de tools/blender/export_heads.py (Workspace.MogLife_Heads, inséré depuis
	Roblox ou par Accueil > Importer 3D) dans ReplicatedStorage.Bodies et ReplicatedStorage.Style.
	À coller dans la barre de commande de Studio, en mode édition. Ensuite : Ctrl+S.
	Chaque pièce reprend la texture et les réglages de celle qu'elle remplace (même atlas, mêmes coordonnées) ; le
	chouchou (Head_Tie), nouveau, ceux de la tête. Rien n'est remplacé si une pièce n'a pas d'ancienne correspondante.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local imported = workspace:FindFirstChild("MogLife_Heads")
if not imported then
	warn("[install_heads] MogLife_Heads introuvable dans Workspace.")
	return
end

local pairsToSwap = {}
for _, part in imported:GetDescendants() do
	if part:IsA("MeshPart") then
		local folder = ReplicatedStorage[if string.find(part.Name, "__", 1, true) then "Style" else "Bodies"]
		local old = folder:FindFirstChild(part.Name)
		local model = old or folder:FindFirstChild((string.gsub(part.Name, "_Tie$", "")))
		if not model then
			warn(`[install_heads] {part.Name} : aucune pièce à remplacer. Rien n'a été changé.`)
			return
		end
		table.insert(pairsToSwap, { part = part, old = old, model = model, folder = folder })
	end
end

for _, swap in pairsToSwap do
	local part, model = swap.part, swap.model
	part.TextureID = ""
	for _, child in part:GetChildren() do
		child:Destroy()
	end
	for _, child in model:GetChildren() do
		child:Clone().Parent = part
	end
	for _, property in { "Color", "Material", "CollisionFidelity", "CanCollide", "CanTouch", "CanQuery", "Anchored" } do
		(part :: any)[property] = (model :: any)[property]
	end
	part.CFrame = model.CFrame
	part.Parent = swap.folder
end
for _, swap in pairsToSwap do
	if swap.old then
		swap.old:Destroy()
	end
end
-- Calottes des crânes rasés, retirées (un casque plus clair que la peau)
for _, old in ReplicatedStorage.Style:GetChildren() do
	if string.find(old.Name, "__Mohawk__Head_Skin$") or string.find(old.Name, "__ShinyBald__Head_Skin$") then
		old:Destroy()
	end
end
imported:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Têtes et coupes")
print(`[install_heads] {#pairsToSwap} pièces rangées`)
