-- Zone de saison côté client (D140, design/02_MECANIQUES/SAISONS.md, SeasonService) : tout est local.
-- - Guirlandes (tag "XmasBulb", attribut Phase) : les ampoules changent de couleur à tour de rôle, seulement près de
--   la caméra (téléphone). Elles servent au village et aux maisons de Noël (le serveur ne sort la décoration d'une
--   maison que chez qui l'a gagnée et allumée).
-- - Panneau de la porte (tag "SeasonSign") : nom de la saison quand elle est ouverte, « ouvre dans … » sinon.
-- - Neige qui tombe (tag "SeasonSnow") : seulement pendant la saison.
-- - Message d'accueil la première fois qu'on entre dans le village pendant la session.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Seasons = require(ReplicatedStorage.Shared.Config.Seasons)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Ui = require(script.Parent.Parent.Ui)

local BULB_TAG = "XmasBulb"
local SIGN_TAG = "SeasonSign"
local SNOW_TAG = "SeasonSnow"
local HOUSE = Seasons.XmasHouse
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

-- ------------------------------------------------------------------ neige et accueil
local function applySnow(part: Instance)
	local emitter = part:FindFirstChild("Flakes") :: ParticleEmitter?
	if not emitter then
		if not isOpen() then
			return
		end
		local snow = Seasons.Snowfall
		local flakes = Instance.new("ParticleEmitter")
		flakes.Name = "Flakes"
		flakes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		flakes.Rate = snow.Rate
		flakes.Lifetime = snow.Lifetime
		flakes.Speed = snow.Speed
		flakes.Size = NumberSequence.new(snow.Size)
		flakes.SpreadAngle = Vector2.new(12, 12)
		flakes.EmissionDirection = Enum.NormalId.Bottom
		flakes.LightEmission = 0.3
		flakes.Parent = part
		emitter = flakes
	end
	(emitter :: ParticleEmitter).Enabled = isOpen()
end

local function refreshSnow()
	for _, part in CollectionService:GetTagged(SNOW_TAG) do
		applySnow(part)
	end
end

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
	CollectionService:GetInstanceAddedSignal(SNOW_TAG):Connect(applySnow)
	workspace:GetAttributeChangedSignal("SeasonOpen"):Connect(function()
		refreshSnow()
		refreshSigns()
	end)
	refreshSnow()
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
			checkWelcome()
		end
	end)
end

return SeasonController
