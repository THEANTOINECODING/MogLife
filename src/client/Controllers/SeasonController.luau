-- Zone de saison côté client (D140, design/02_MECANIQUES/SAISONS.md, SeasonService) : tout est local.
-- - Guirlandes (tag "XmasBulb", attribut Phase) : les ampoules changent de couleur à tour de rôle, seulement près de
--   la caméra (téléphone). Elles servent au village et aux maisons de Noël (le serveur ne sort la décoration d'une
--   maison que chez qui l'a gagnée et allumée). Les ampoules 3D du village (pièces Blender « …_Bulb1 » à « …_Bulb4 »
--   dans Workspace.MapProps) font pareil, chaque groupe d'ampoules prenant la couleur suivante.
-- - Panneau de la porte (tag "SeasonSign") : nom de la saison quand elle est ouverte, « ouvre dans … » sinon.
-- - Neige, aura du sapin, étoiles, fumée : src/client/SeasonFx.luau, seulement pendant la saison.
-- - Message d'accueil la première fois qu'on entre dans le village pendant la session.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Seasons = require(ReplicatedStorage.Shared.Config.Seasons)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local SeasonFx = require(script.Parent.Parent.SeasonFx)
local Ui = require(script.Parent.Parent.Ui)

local BULB_TAG = "XmasBulb"
local SIGN_TAG = "SeasonSign"
local SNOW_TAG = "SeasonSnow"
local HOUSE = Seasons.XmasHouse
local PROPS_FOLDER = "MapProps" -- décors posés par PropService
local MESH_BULB = "^Season_.+_Bulb(%d)$" -- pièces lumineuses du village (tools/blender/props_season.py)
local SIGN_REFRESH = 1 -- secondes entre deux mises à jour du compte à rebours

local player = Players.LocalPlayer

local UIController

local bulbs: { [BasePart]: number } = {} -- ampoule -> phase
local signs: { [BasePart]: TextLabel } = {}
local welcomed = false

local SeasonController = {}

local function isOpen(): boolean
	return workspace:GetAttribute("SeasonOpen") == true
end

local function seasonId(): string
	local id = workspace:GetAttribute("SeasonId")
	return if typeof(id) == "string" then id else Seasons.Current.id
end

local function countdown(): string
	local opensAt = workspace:GetAttribute("SeasonOpensAt")
	local seconds = math.max((if typeof(opensAt) == "number" then opensAt else 0) - workspace:GetServerTimeNow(), 0)
	local days = seconds // 86_400
	local hours = (seconds % 86_400) // 3_600
	local minutes = (seconds % 3_600) // 60
	return if days > 0
		then Texts.Get("Weekly.TimeDays", { days = days, hours = hours })
		else Texts.Get("Weekly.TimeHours", { hours = hours, minutes = minutes })
end

-- ------------------------------------------------------------------ guirlandes
local function addBulb(part: Instance)
	if part:IsA("BasePart") then
		local phase = part:GetAttribute("Phase")
		bulbs[part] = if typeof(phase) == "number" then phase else 0
	end
end

local function addMeshBulb(part: Instance)
	local group = part:IsA("BasePart") and part.Name:match(MESH_BULB)
	if group then
		bulbs[part :: BasePart] = tonumber(group) :: number - 1
	end
end

local function watchMeshBulbs()
	local props = workspace:WaitForChild(PROPS_FOLDER, 60)
	if not props then
		return
	end
	for _, part in props:GetDescendants() do
		addMeshBulb(part)
	end
	props.DescendantAdded:Connect(addMeshBulb)
	props.DescendantRemoving:Connect(function(part)
		if part:IsA("BasePart") then
			bulbs[part] = nil
		end
	end)
end

local function blink(step: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local colors = HOUSE.Colors
	for part, phase in bulbs do
		if (part.Position - eye).Magnitude <= HOUSE.LightDistance then
			part.Color = colors[(phase + step) % #colors + 1]
		end
	end
end

-- ------------------------------------------------------------------ panneau de la porte
local function addSign(part: Instance)
	if not part:IsA("BasePart") or signs[part] then
		return
	end
	local gui = Ui.create("BillboardGui", {
		Name = "SeasonSignGui",
		Size = UDim2.fromScale(26, 5),
		LightInfluence = 0,
		MaxDistance = 220,
		Parent = part,
	})
	signs[part] = Ui.label({
		Size = UDim2.fromScale(1, 1),
		TextScaled = true,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Parent = gui,
	})
	Ui.outline(signs[part], 3, Color3.fromRGB(150, 20, 30))
end

local function refreshSigns()
	local id = seasonId()
	local text = if isOpen()
		then Texts.Get(`Season.Name.{id}`)
		else Texts.Get(`Season.Closed.{id}`, { time = countdown() })
	for part, label in signs do
		if part.Parent then
			label.Text = text
		else
			signs[part] = nil
		end
	end
end

-- ------------------------------------------------------------------ accueil
-- La neige tombe au-dessus du village : le joueur est dans la zone quand il est sous l'émetteur
local function checkWelcome()
	if welcomed or not isOpen() then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	for _, part in CollectionService:GetTagged(SNOW_TAG) do
		if part:IsA("BasePart") then
			local offset = part.CFrame:PointToObjectSpace(root.Position)
			if math.abs(offset.X) <= part.Size.X / 2 and math.abs(offset.Z) <= part.Size.Z / 2 then
				welcomed = true
				UIController.Toast(Texts.Get(`Season.Welcome.{seasonId()}`), 4)
				return
			end
		end
	end
end

function SeasonController.Init(controllers)
	UIController = controllers.UIController
end

function SeasonController.Start()
	for _, part in CollectionService:GetTagged(BULB_TAG) do
		addBulb(part)
	end
	CollectionService:GetInstanceAddedSignal(BULB_TAG):Connect(addBulb)
	CollectionService:GetInstanceRemovedSignal(BULB_TAG):Connect(function(part)
		bulbs[part :: BasePart] = nil
	end)
	for _, part in CollectionService:GetTagged(SIGN_TAG) do
		addSign(part)
	end
	CollectionService:GetInstanceAddedSignal(SIGN_TAG):Connect(addSign)
	task.spawn(watchMeshBulbs)
	SeasonFx.Start()
	workspace:GetAttributeChangedSignal("SeasonOpen"):Connect(function()
		SeasonFx.Refresh(isOpen())
		refreshSigns()
	end)
	SeasonFx.Refresh(isOpen())
	refreshSigns()

	task.spawn(function()
		local step = 0
		while true do
			task.wait(HOUSE.BlinkEvery)
			step += 1
			blink(step)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(SIGN_REFRESH)
			refreshSigns()
			SeasonFx.Refresh(isOpen())
			checkWelcome()
		end
	end)
end

return SeasonController
