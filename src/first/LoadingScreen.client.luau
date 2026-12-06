-- Écran de chargement (ReplicatedFirst, 06/12/2026) : remplace celui de Roblox dès la première image.
-- Fond violet → orange avec rayons qui tournent, titre qui pulse, 💪 qui fléchit, barre de progression réelle
-- (fichiers encore à charger + jeu chargé + client prêt), astuces drôles qui défilent, bouton « Skip » de secours.
-- Il part quand le jeu est chargé et que le client a lancé ses contrôleurs (attribut ClientReady du joueur,
-- src/client/init.client.luau), au plus tôt après Balance.Loading.MinTime, au plus tard après MaxTime.
-- Les textes et réglages arrivent avec ReplicatedStorage.Shared : jusque-là, seul le fond animé est affiché.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local TOP = Color3.fromRGB(46, 18, 84)
local BOTTOM = Color3.fromRGB(255, 120, 40)
local GOLD = Color3.fromRGB(255, 214, 90)

local gui = Instance.new("ScreenGui")
gui.Name = "MogLoading"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local root = Instance.new("Frame")
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.new(1, 1, 1)
root.BorderSizePixel = 0
root.Parent = gui
local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new(TOP, BOTTOM)
gradient.Rotation = 90
gradient.Parent = root

-- Rayons qui tournent derrière le titre (bandes claires qui s'effacent vers le bord)
local rays = Instance.new("Frame")
rays.AnchorPoint = Vector2.new(0.5, 0.5)
rays.Position = UDim2.fromScale(0.5, 0.42)
rays.Size = UDim2.fromScale(2.2, 2.2)
rays.SizeConstraint = Enum.SizeConstraint.RelativeXX
rays.BackgroundTransparency = 1
rays.Parent = root

local function addRays(count: number)
	for i = 1, count do
		local ray = Instance.new("Frame")
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(0.035, 1)
		ray.Rotation = (i - 1) * 180 / count
		ray.BackgroundColor3 = Color3.fromRGB(255, 236, 200)
		ray.BackgroundTransparency = 0.86
		ray.BorderSizePixel = 0
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = ray
		ray.Parent = rays
	end
end

-- Contenu (dans un cadre qui garde ses proportions sur téléphone comme sur PC)
local content = Instance.new("Frame")
content.AnchorPoint = Vector2.new(0.5, 0.5)
content.Position = UDim2.fromScale(0.5, 0.5)
content.Size = UDim2.fromScale(0.9, 0.86)
content.BackgroundTransparency = 1
content.Parent = root
local ratio = Instance.new("UIAspectRatioConstraint")
ratio.AspectRatio = 1.5
ratio.Parent = content

local function label(name: string, size: UDim2, position: UDim2, color: Color3, stroke: number?): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Size = size
	text.Position = position
	text.BackgroundTransparency = 1
	text.Font = FONT
	text.TextScaled = true
	text.TextColor3 = color
	text.Text = ""
	if stroke then
		local outline = Instance.new("UIStroke")
		outline.Thickness = stroke
		outline.Color = Color3.fromRGB(30, 10, 50)
		outline.Parent = text
	end
	text.Parent = content
	return text
end

local flex = label("Flex", UDim2.fromScale(0.2, 0.26), UDim2.fromScale(0.5, 0.17), Color3.new(1, 1, 1))
flex.Text = "💪"
local title = label("Title", UDim2.fromScale(0.82, 0.24), UDim2.fromScale(0.5, 0.42), GOLD, 4)
local titleScale = Instance.new("UIScale")
titleScale.Parent = title
local subtitle = label("Subtitle", UDim2.fromScale(0.7, 0.085), UDim2.fromScale(0.5, 0.57), Color3.new(1, 1, 1), 2.5)

-- Barre de progression
local track = Instance.new("Frame")
track.AnchorPoint = Vector2.new(0.5, 0.5)
track.Position = UDim2.fromScale(0.5, 0.71)
track.Size = UDim2.fromScale(0.62, 0.055)
track.BackgroundColor3 = Color3.fromRGB(30, 10, 50)
track.BackgroundTransparency = 0.35
track.BorderSizePixel = 0
track.Parent = content
Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
local trackStroke = Instance.new("UIStroke")
trackStroke.Thickness = 2.5
trackStroke.Color = Color3.fromRGB(255, 236, 200)
trackStroke.Parent = track
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0.02, 1)
fill.BackgroundColor3 = Color3.new(1, 1, 1)
fill.BorderSizePixel = 0
fill.Parent = track
Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
local fillGradient = Instance.new("UIGradient")
fillGradient.Color = ColorSequence.new(GOLD, Color3.fromRGB(255, 140, 60))
fillGradient.Parent = fill

local progressText = label("Progress", UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.5, 0.79), Color3.new(1, 1, 1), 1.5)
local tip = label("Tip", UDim2.fromScale(0.86, 0.075), UDim2.fromScale(0.5, 0.9), Color3.fromRGB(255, 240, 220), 1.5)

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -16, 1, -16)
skip.Size = UDim2.fromOffset(120, 48)
skip.BackgroundColor3 = Color3.fromRGB(30, 10, 50)
skip.BackgroundTransparency = 0.25
skip.Font = FONT
skip.TextScaled = true
skip.TextColor3 = Color3.new(1, 1, 1)
skip.Text = ""
skip.Visible = false
skip.Parent = root
Instance.new("UICorner", skip).CornerRadius = UDim.new(0.3, 0)
local skipPad = Instance.new("UIPadding")
skipPad.PaddingTop = UDim.new(0.2, 0)
skipPad.PaddingBottom = UDim.new(0.2, 0)
skipPad.Parent = skip

-- ------------------------------------------------------------------ animation
local started = os.clock()
local shown = 0 -- progression affichée (lissée)
local maxQueue = 1
local done = false
local raySpeed = 6

local beat = RunService.RenderStepped:Connect(function(dt)
	local t = os.clock() - started
	rays.Rotation += raySpeed * dt
	-- Le 💪 fléchit : petit rebond et bascule, comme un biceps qu'on gonfle
	local pump = math.max(0, math.sin(t * 4.2))
	flex.Rotation = -12 + pump * 18
	flex.Size = UDim2.fromScale(0.2 + pump * 0.03, 0.26 + pump * 0.04)
	titleScale.Scale = 1 + math.sin(t * 2.6) * 0.035
end)

-- ------------------------------------------------------------------ textes et réglages (dès que Shared arrive)
local shared = ReplicatedStorage:WaitForChild("Shared")
local Texts = require(shared:WaitForChild("Config"):WaitForChild("Texts")) :: any
local Balance = require(shared.Config:WaitForChild("Balance")) :: any
local LOADING = Balance.Loading
raySpeed = LOADING.RaySpeed
addRays(LOADING.Rays)
title.Text = Texts.Get("Loading.Title")
subtitle.Text = Texts.Get("Loading.Subtitle")
skip.Text = Texts.Get("Loading.Skip")

local tipIndex = math.random(1, LOADING.Tips)
local function showTip()
	tip.Text = Texts.Get(`Loading.Tip.{tipIndex}`)
	tip.TextTransparency = 1
	TweenService:Create(tip, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
	tipIndex = tipIndex % LOADING.Tips + 1
end
showTip()
task.spawn(function()
	while not done do
		task.wait(LOADING.TipEvery)
		if not done then
			showTip()
		end
	end
end)

local function ready(): boolean
	return game:IsLoaded() and player:GetAttribute("ClientReady") == true
end

-- Part : le titre grossit, tout s'efface, puis l'écran est détruit
local function finish()
	if done then
		return
	end
	done = true
	shown = 1
	fill.Size = UDim2.fromScale(1, 1)
	progressText.Text = Texts.Get("Loading.Ready")
	skip.Visible = false
	local fade = TweenInfo.new(LOADING.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.wait(0.35)
	TweenService:Create(titleScale, fade, { Scale = 1.35 }):Play()
	TweenService:Create(root, fade, { BackgroundTransparency = 1 }):Play()
	for _, item in root:GetDescendants() do
		if item:IsA("TextLabel") or item:IsA("TextButton") then
			TweenService:Create(item, fade, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif item:IsA("Frame") then
			TweenService:Create(item, fade, { BackgroundTransparency = 1 }):Play()
		elseif item:IsA("UIStroke") then
			TweenService:Create(item, fade, { Transparency = 1 }):Play()
		end
	end
	task.wait(LOADING.FadeTime)
	beat:Disconnect()
	gui:Destroy()
end

skip.Activated:Connect(finish)

while not done do
	local dt = task.wait()
	local elapsed = os.clock() - started
	-- Progression : fichiers chargés (60 %), jeu chargé (25 %), client prêt (15 %)
	local queue = ContentProvider.RequestQueueSize
	maxQueue = math.max(maxQueue, queue)
	local assets = 1 - queue / maxQueue
	local target = assets * 0.6
		+ (if game:IsLoaded() then 0.25 else 0)
		+ (if player:GetAttribute("ClientReady") == true then 0.15 else 0)
	-- Jamais en arrière ; ne colle pas à 100 % avant d'être vraiment prêt
	target = math.min(math.max(target, shown), if ready() then 1 else 0.96)
	shown += (target - shown) * math.min(1, dt * 4)
	fill.Size = UDim2.fromScale(math.max(shown, 0.02), 1)
	progressText.Text = Texts.Get("Loading.Progress", { percent = math.floor(shown * 100) })
	if elapsed >= LOADING.SkipAfter then
		skip.Visible = true
	end
	if (ready() and elapsed >= LOADING.MinTime) or elapsed >= LOADING.MaxTime then
		finish()
	end
end
