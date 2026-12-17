-- Écran de chargement (ReplicatedFirst, refait le 10/12/2026, D150) : remplace celui de Roblox dès la première image.
-- Style BD, comme le jeu : fond violet à rayons qui tournent, trame de points, logo épais incliné, bulles.
-- Le GOD MOGGER en 3D (le vrai modèle du jeu, Outfit.Build dans un ViewportFrame) enchaîne des développés au-dessus
-- de la tête avec une barre qui EST la barre de progression : un disque de plus de chaque côté à chaque palier, des
-- disques de plus en plus gros, et la barre plie sous le poids (compteur de kilos absurde). Il transpire et tremble
-- de plus en plus. Il donne les astuces dans une bulle de BD. Quand tout est prêt : barre verrouillée au-dessus de la
-- tête, « MOGGED! » qui éclate, flash, et on entre en jeu.
-- Il part quand le jeu est chargé et que le client a lancé ses contrôleurs (attribut ClientReady du joueur,
-- src/client/init.client.luau), au plus tôt après Balance.Loading.MinTime, au plus tard après MaxTime.
-- Les textes, réglages et modèles arrivent avec ReplicatedStorage : jusque-là, le fond animé et un 💪 qui pulse.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local INK = Color3.fromRGB(29, 20, 48) -- contour commun de l'interface du jeu (Ui.Ink)
local TOP = Color3.fromRGB(38, 14, 74)
local BOTTOM = Color3.fromRGB(128, 32, 140)
local GOLD = Color3.fromRGB(255, 205, 70)
local CREAM = Color3.fromRGB(255, 236, 200)
local PINK = Color3.fromRGB(255, 120, 200)
local PLATE_COLORS = {
	Color3.fromRGB(255, 196, 60),
	Color3.fromRGB(230, 60, 70),
	Color3.fromRGB(120, 60, 220),
	Color3.fromRGB(40, 190, 120),
	Color3.fromRGB(45, 40, 60),
}

local gui = Instance.new("ScreenGui")
gui.Name = "MogLoading"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.ScreenInsets = Enum.ScreenInsets.None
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

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or INK
	s.ApplyStrokeMode = if parent:IsA("TextLabel") or parent:IsA("TextButton")
		then Enum.ApplyStrokeMode.Contextual
		else Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function frame(parent: Instance, color: Color3, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function label(name: string, parent: Instance, color: Color3, outline: number?): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.BackgroundTransparency = 1
	text.Font = FONT
	text.TextScaled = true
	text.TextColor3 = color
	text.Text = ""
	if outline then
		stroke(text, outline)
	end
	text.Parent = parent
	return text
end

-- ------------------------------------------------------------------ fond : rayons, trame de points
local rays = frame(root, Color3.new(), 1)
rays.Size = UDim2.fromScale(2.6, 2.6)
rays.SizeConstraint = Enum.SizeConstraint.RelativeXX

local function addRays(count: number)
	for i = 1, count do
		local ray = frame(rays, if i % 2 == 0 then CREAM else PINK, 0.88)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(0.05, 1)
		ray.Rotation = (i - 1) * 180 / count
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = ray
	end
end

-- Trame de points de BD dans deux coins (points de plus en plus petits vers le centre de l'écran)
local function halftone(anchor: Vector2, xDir: number, yDir: number)
	for gx = 0, 7 do
		for gy = 0, 5 do
			local fade = 1 - (gx + gy) / 12
			if fade > 0.05 then
				local dot = frame(root, Color3.new(1, 1, 1), 0.82)
				dot.Size = UDim2.fromScale(0.016 * fade, 0.016 * fade)
				dot.SizeConstraint = Enum.SizeConstraint.RelativeXX
				dot.Position = UDim2.fromScale(anchor.X + xDir * gx * 0.028, anchor.Y + yDir * gy * 0.05)
				corner(dot, UDim.new(1, 0))
			end
		end
	end
end
halftone(Vector2.new(0.02, 0.96), 1, -1)
halftone(Vector2.new(0.98, 0.04), -1, 1)

-- Contenu : un cadre qui garde ses proportions (téléphone en paysage ou portrait, tablette, PC, télé)
local content = frame(root, Color3.new(), 1)
content.Position = UDim2.fromScale(0.5, 0.5)
content.Size = UDim2.fromScale(0.96, 0.92)
local ratio = Instance.new("UIAspectRatioConstraint")
ratio.AspectRatio = 1.6
ratio.Parent = content

-- ------------------------------------------------------------------ le héros (fenêtre 3D)
local hero = frame(content, Color3.new(), 1)
hero.Name = "Hero"
local glow = frame(hero, CREAM, 0.8)
glow.Position = UDim2.fromScale(0.5, 0.55)
glow.Size = UDim2.fromScale(0.7, 0.7)
glow.SizeConstraint = Enum.SizeConstraint.RelativeYY
corner(glow, UDim.new(1, 0))
local glowScale = Instance.new("UIScale")
glowScale.Parent = glow

local viewport = Instance.new("ViewportFrame")
viewport.Name = "GodMogger"
viewport.Size = UDim2.fromScale(1, 1)
viewport.BackgroundTransparency = 1
viewport.Ambient = Color3.fromRGB(165, 140, 190)
viewport.LightColor = Color3.fromRGB(255, 238, 215)
viewport.LightDirection = Vector3.new(-0.5, -0.8, 0.9)
viewport.Parent = hero
local camera = Instance.new("Camera")
camera.FieldOfView = 30
camera.Parent = viewport
viewport.CurrentCamera = camera

-- En attendant le modèle : un 💪 qui fléchit
local placeholder = label("Flex", hero, Color3.new(1, 1, 1))
placeholder.Position = UDim2.fromScale(0.5, 0.5)
placeholder.Size = UDim2.fromScale(0.4, 0.3)
placeholder.Text = "💪"

-- Compteur de kilos sur la barre (autocollant incliné qui saute à chaque disque)
local weight = label("Weight", content, GOLD, 4)
weight.Rotation = -5
local weightScale = Instance.new("UIScale")
weightScale.Parent = weight

-- ------------------------------------------------------------------ logo
local logo = frame(content, Color3.new(), 1)
logo.Name = "Logo"
logo.Rotation = -4
local logoShadow = label("TitleShadow", logo, INK, 6)
logoShadow.Position = UDim2.new(0.5, 6, 0.5, 7)
logoShadow.Size = UDim2.fromScale(1, 1)
local title = label("Title", logo, GOLD, 6)
title.Position = UDim2.fromScale(0.5, 0.5)
title.Size = UDim2.fromScale(1, 1)
local titleShine = Instance.new("UIGradient")
titleShine.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, GOLD),
	ColorSequenceKeypoint.new(0.45, GOLD),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 250, 225)),
	ColorSequenceKeypoint.new(0.55, GOLD),
	ColorSequenceKeypoint.new(1, GOLD),
})
titleShine.Rotation = 20
titleShine.Parent = title
local logoScale = Instance.new("UIScale")
logoScale.Parent = logo

-- Bandeau du sous-titre (pastille sombre bordée d'or, comme les boutons du jeu)
local ribbon = frame(content, INK, 0.1)
ribbon.Name = "Ribbon"
ribbon.Rotation = -2
corner(ribbon, UDim.new(1, 0))
stroke(ribbon, 3, GOLD)
local subtitle = label("Subtitle", ribbon, Color3.new(1, 1, 1))
subtitle.Position = UDim2.fromScale(0.5, 0.5)
subtitle.Size = UDim2.fromScale(0.9, 0.7)

-- ------------------------------------------------------------------ bulle de BD (astuces dites par le héros)
local bubble = frame(content, Color3.new(1, 1, 1))
bubble.Name = "Bubble"
corner(bubble, UDim.new(0.22, 0))
stroke(bubble, 4)
local tail = frame(bubble, Color3.new(1, 1, 1))
tail.Size = UDim2.fromScale(0.21, 0.21)
tail.SizeConstraint = Enum.SizeConstraint.RelativeYY
tail.Rotation = 45
tail.ZIndex = 0
stroke(tail, 4)
local tailCover = frame(bubble, Color3.new(1, 1, 1)) -- cache le contour de la queue côté bulle
tailCover.ZIndex = 2
local tip = label("Tip", bubble, INK)
tip.Position = UDim2.fromScale(0.5, 0.5)
tip.Size = UDim2.fromScale(0.88, 0.76)
tip.TextWrapped = true
tip.ZIndex = 3
local bubbleScale = Instance.new("UIScale")
bubbleScale.Parent = bubble

-- ------------------------------------------------------------------ progression (pastille + fine barre)
local pill = frame(content, INK, 0.15)
pill.Name = "Progress"
corner(pill, UDim.new(1, 0))
stroke(pill, 3, GOLD)
local progressText = label("ProgressText", pill, Color3.new(1, 1, 1))
progressText.Position = UDim2.fromScale(0.5, 0.36)
progressText.Size = UDim2.fromScale(0.86, 0.46)
local track = frame(pill, Color3.fromRGB(70, 50, 100))
track.Position = UDim2.fromScale(0.5, 0.76)
track.Size = UDim2.fromScale(0.82, 0.16)
corner(track, UDim.new(1, 0))
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0.02, 1)
fill.BackgroundColor3 = Color3.new(1, 1, 1)
fill.BorderSizePixel = 0
fill.Parent = track
corner(fill, UDim.new(1, 0))
local fillGradient = Instance.new("UIGradient")
fillGradient.Color = ColorSequence.new(GOLD, Color3.fromRGB(255, 120, 60))
fillGradient.Parent = fill

-- ------------------------------------------------------------------ « MOGGED! » final, flash
local burst = frame(content, Color3.new(), 1)
burst.Name = "Burst"
burst.Visible = false
burst.SizeConstraint = Enum.SizeConstraint.RelativeYY
-- Étoile : des carrés tournés, d'abord avec contour, puis les mêmes sans contour par-dessus (seule la silhouette
-- extérieure garde son trait)
for layer = 1, 2 do
	for i = 0, 3 do
		local spike = frame(burst, if layer == 1 then GOLD else Color3.fromRGB(255, 225, 90))
		spike.Position = UDim2.fromScale(0.5, 0.5)
		spike.Size = UDim2.fromScale(0.6, 0.6)
		spike.Rotation = i * 22.5
		spike.ZIndex = layer
		if layer == 1 then
			stroke(spike, 6)
		end
	end
end
local mogged = label("Mogged", burst, Color3.new(1, 1, 1), 6)
mogged.Position = UDim2.fromScale(0.5, 0.5)
mogged.Size = UDim2.fromScale(0.95, 0.32)
mogged.Rotation = -8
mogged.ZIndex = 3
local burstScale = Instance.new("UIScale")
burstScale.Scale = 0
burstScale.Parent = burst

local flash = frame(root, Color3.new(1, 1, 1), 1)
flash.AnchorPoint = Vector2.zero
flash.Size = UDim2.fromScale(1, 1)
flash.ZIndex = 10

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -16, 1, -16)
skip.Size = UDim2.fromOffset(120, 48)
skip.BackgroundColor3 = INK
skip.BackgroundTransparency = 0.2
skip.Font = FONT
skip.TextScaled = true
skip.TextColor3 = Color3.new(1, 1, 1)
skip.Text = ""
skip.Visible = false
skip.Parent = root
corner(skip, UDim.new(0.3, 0))
stroke(skip, 2.5, GOLD)
local skipPad = Instance.new("UIPadding")
skipPad.PaddingTop = UDim.new(0.2, 0)
skipPad.PaddingBottom = UDim.new(0.2, 0)
skipPad.Parent = skip

-- ------------------------------------------------------------------ mise en page : paysage ou portrait
-- Le jeu se joue dans les deux sens sur téléphone (StarterGui.ScreenOrientation = Sensor). Positions et tailles en
-- part du cadre de contenu ; la queue de la bulle pointe vers le héros.
type Slot = { position: UDim2, size: UDim2 }
type Layout = {
	ratio: number,
	rays: UDim2,
	tail: UDim2,
	cover: Slot,
	items: { [GuiObject]: Slot },
}
local LAYOUTS: { [string]: Layout } = {
	Landscape = {
		ratio = 1.6,
		rays = UDim2.fromScale(0.36, 0.5),
		tail = UDim2.fromScale(0, 0.55),
		cover = { position = UDim2.fromScale(0.05, 0.55), size = UDim2.fromScale(0.08, 0.36) },
		items = {
			[hero] = { position = UDim2.fromScale(0.34, 0.52), size = UDim2.fromScale(0.64, 1.04) },
			[weight] = { position = UDim2.fromScale(0.34, 0.07), size = UDim2.fromScale(0.28, 0.1) },
			[logo] = { position = UDim2.fromScale(0.8, 0.16), size = UDim2.fromScale(0.4, 0.2) },
			[ribbon] = { position = UDim2.fromScale(0.8, 0.32), size = UDim2.fromScale(0.36, 0.08) },
			[bubble] = { position = UDim2.fromScale(0.79, 0.58), size = UDim2.fromScale(0.36, 0.25) },
			[pill] = { position = UDim2.fromScale(0.79, 0.86), size = UDim2.fromScale(0.34, 0.12) },
			[burst] = { position = UDim2.fromScale(0.34, 0.5), size = UDim2.fromScale(0.7, 0.7) },
		},
	},
	Portrait = {
		ratio = 0.56,
		rays = UDim2.fromScale(0.5, 0.42),
		tail = UDim2.fromScale(0.5, 0),
		cover = { position = UDim2.fromScale(0.5, 0.11), size = UDim2.fromScale(0.13, 0.2) },
		items = {
			[logo] = { position = UDim2.fromScale(0.5, 0.075), size = UDim2.fromScale(0.9, 0.09) },
			[ribbon] = { position = UDim2.fromScale(0.5, 0.15), size = UDim2.fromScale(0.82, 0.042) },
			[weight] = { position = UDim2.fromScale(0.5, 0.21), size = UDim2.fromScale(0.56, 0.05) },
			[hero] = { position = UDim2.fromScale(0.5, 0.47), size = UDim2.fromScale(1.05, 0.48) },
			[bubble] = { position = UDim2.fromScale(0.5, 0.77), size = UDim2.fromScale(0.9, 0.12) },
			[pill] = { position = UDim2.fromScale(0.5, 0.91), size = UDim2.fromScale(0.8, 0.065) },
			[burst] = { position = UDim2.fromScale(0.5, 0.45), size = UDim2.fromScale(0.5, 0.5) },
		},
	},
}
local laidOut = Vector2.zero -- taille de l'écran à la dernière mise en page
local function layout()
	local area = root.AbsoluteSize
	laidOut = area
	local mode = if area.Y > area.X then LAYOUTS.Portrait else LAYOUTS.Landscape
	ratio.AspectRatio = mode.ratio
	rays.Position = mode.rays
	tail.Position = mode.tail
	tailCover.Position = mode.cover.position
	tailCover.Size = mode.cover.size
	for item, slot in mode.items do
		item.Position = slot.position
		item.Size = slot.size
	end
end
layout()
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

-- ------------------------------------------------------------------ le GOD MOGGER et sa barre
type Piece = { part: BasePart, rest: CFrame, role: string }
type Drop = { part: BasePart, velocity: Vector3, age: number }
type Arm = { shoulder: Vector3, elbow: Vector3, grip: Vector3, side: number }
type Plate = { part: BasePart, x: number, diameter: number, shownAt: number? }

local rig: {
	pieces: { Piece },
	arms: { [string]: Arm },
	head: Vector3,
	model: Model,
	bar: { BasePart },
	plates: { Plate },
}? =
	nil
local drops: { Drop } = {}
local phase = 0 -- avancement des développés (1 = une répétition)
local lock = 0 -- 0 : développés, 1 : barre verrouillée au-dessus de la tête (fin du chargement)
local shown = 0 -- progression affichée (lissée)
local platesShown = 0
local whip = 0 -- la barre vibre quand un disque arrive ou en haut d'une répétition
local shake = 0 -- secousse de la caméra (fin)
local done = false
local raySpeed = 8
local settings: any = nil
local onRep: (() -> ())? = nil
local lastBody = CFrame.new()

local ROLE_OF = {
	RightUpperArm = "RightUpper",
	RightLowerArm = "RightFore",
	RightHand = "RightFore",
	LeftUpperArm = "LeftUpper",
	LeftLowerArm = "LeftFore",
	LeftHand = "LeftFore",
}

local function newPart(model: Model, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material)
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function buildHero(): boolean
	local shared = ReplicatedStorage:WaitForChild("Shared")
	local bodies = ReplicatedStorage:WaitForChild("Bodies", 20)
	local style = ReplicatedStorage:WaitForChild("Style", 20)
	if not bodies or not style or not bodies:WaitForChild("GodMogger_RightHand", 20) then
		return false
	end
	local Outfit = require(shared:WaitForChild("Outfit")) :: any
	local Look = require(shared:WaitForChild("Look")) :: any
	local BodySkeleton = require(shared.Config:WaitForChild("BodySkeleton")) :: any
	local skeleton = BodySkeleton.GodMogger
	local look = Look.Default()
	look.Expression = "Determined"
	-- Tête à sa place d'origine : relevée, elle toucherait la barre bras tendus
	local model = Outfit.Build("GodMogger", settings.HeroItems, { look = look, lowHead = true }) :: Model?
	if not model or not skeleton then
		return false
	end
	-- Articulations, depuis le squelette : épaule en haut du bras, coude entre bras et avant-bras, poignée au centre
	-- de la main modélisée
	local arms: { [string]: Arm } = {}
	for name, side in { Right = 1, Left = -1 } do
		local upper = skeleton[name .. "UpperArm"]
		local lower = skeleton[name .. "LowerArm"]
		local span = upper.Y - lower.Y
		local grip = skeleton[name .. "Hand"]
		for _, item in model:GetChildren() do
			if item:IsA("BasePart") and item:GetAttribute("BodyPart") == name .. "Hand" then
				grip = item.Position
				break
			end
		end
		arms[name] = {
			shoulder = upper + Vector3.new(0, span * 0.8, 0),
			elbow = upper - Vector3.new(0, span * 0.67, 0),
			grip = grip,
			side = side,
		}
	end
	local pieces: { Piece } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			local bodyPart = item:GetAttribute("BodyPart")
			table.insert(pieces, {
				part = item,
				rest = item.CFrame,
				role = (if bodyPart then ROLE_OF[bodyPart] else nil) or "Body",
			})
			item.CastShadow = false
		end
	end
	-- Podium doré sous ses pieds
	local podium = newPart(model, Enum.PartType.Cylinder, Vector3.new(0.6, 10, 10), GOLD, Enum.Material.SmoothPlastic)
	podium.CFrame = CFrame.new(0, -0.3, 0) * CFrame.Angles(0, 0, math.rad(90))
	local top = newPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.65, 9.2, 9.2),
		Color3.fromRGB(70, 35, 110),
		Enum.Material.SmoothPlastic
	)
	top.CFrame = CFrame.new(0, -0.27, 0) * CFrame.Angles(0, 0, math.rad(90))
	-- La barre : des segments chromés (elle plie), des disques de plus en plus gros vers les bouts
	local bar: { BasePart } = {}
	for _ = 1, 14 do
		table.insert(
			bar,
			newPart(
				model,
				Enum.PartType.Cylinder,
				Vector3.new(1, 0.42, 0.42),
				Color3.fromRGB(210, 210, 222),
				Enum.Material.Metal
			)
		)
	end
	local plates: { Plate } = {}
	local half = settings.BarLength / 2
	for side = -1, 1, 2 do
		for index = 1, settings.Plates do
			local diameter = 2.2 + (settings.Plates - index + 1) * 0.55 -- les gros contre les mains
			local part = newPart(
				model,
				Enum.PartType.Cylinder,
				Vector3.new(0.5, diameter, diameter),
				PLATE_COLORS[(index - 1) % #PLATE_COLORS + 1],
				Enum.Material.SmoothPlastic
			)
			part.Transparency = 1
			table.insert(plates, { part = part, x = side * (half - 2.6 + (index - 1) * 0.5), diameter = diameter })
		end
	end
	model.Parent = viewport
	rig = {
		pieces = pieces,
		arms = arms,
		head = skeleton.Head,
		model = model,
		bar = bar,
		plates = plates,
	}
	return true
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Avancement d'un développé (0 : barre sur les épaules, 1 : bras tendus) : poussée, verrouillage, descente
local function pressAmount(u: number): number
	if u < 0.4 then
		return smooth(u / 0.4)
	elseif u < 0.55 then
		return 1
	end
	return 1 - smooth((u - 0.55) / 0.45)
end

-- Gouttes de sueur qui jaillissent du front
local function sweat()
	local current = rig
	if not current then
		return
	end
	for _ = 1, 3 do
		local side = if math.random() < 0.5 then -1 else 1
		local part = newPart(
			current.model,
			Enum.PartType.Ball,
			Vector3.new(0.32, 0.32, 0.32),
			Color3.fromRGB(140, 210, 255),
			Enum.Material.Glass
		)
		part.CFrame = CFrame.new(lastBody * (current.head + Vector3.new(side * 0.6, 0.35, -0.6)))
		part.Transparency = 0.15
		table.insert(drops, {
			part = part,
			velocity = Vector3.new(side * (2 + math.random() * 2.5), 4 + math.random() * 2, -1 - math.random()),
			age = 0,
		})
	end
end

local lastU = 0

-- Pose du développé, en directions (repère du corps, x vers l'extérieur du bras, -z vers l'avant) : en bas, la barre
-- devant le menton (coudes en avant, avant-bras dressés) ; en haut, bras tendus au-dessus de la tête
local LOW_UPPER = Vector3.new(0.22, -0.67, -0.71)
local LOW_FORE = Vector3.new(-0.1, 0.8, -0.6)
local HIGH_UPPER = Vector3.new(0.24, 0.97, -0.05)
local HIGH_FORE = Vector3.new(0.05, 1, 0)

-- Rotation qui amène la direction from sur la direction to
local function aim(from: Vector3, to: Vector3): CFrame
	local axis = from:Cross(to)
	local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
	if axis.Magnitude < 1e-4 then
		return CFrame.new()
	end
	return CFrame.fromAxisAngle(axis.Unit, angle)
end

local function animateHero(t: number, dt: number)
	local current = rig
	if not current or not settings then
		return
	end
	-- Les développés accélèrent avec le chargement ; à la fin, la barre reste verrouillée en haut
	local speed = (1 + settings.PressSpeedup * shown) * (1 - lock)
	phase += dt / settings.PressTime * speed
	local u = phase % 1
	if lastU < 0.4 and u >= 0.4 and lock == 0 then
		whip = 1
		if onRep then
			onRep()
		end
	end
	lastU = u
	local press = pressAmount(u) * (1 - lock) + lock

	-- Le corps : il plie les jambes en bas du mouvement et tremble de plus en plus avec le poids
	local strain = shown * 0.06 + lock * 0.05
	local tremble = math.sin(t * 47) * strain + math.sin(t * 31) * strain * 0.6
	local dip = (1 - press) * 0.35
	local body = CFrame.new(tremble, -dip + math.sin(t * 2.2) * 0.04, 0) * CFrame.Angles(math.rad(-3) * press, 0, 0)
	lastBody = body

	local transforms: { [string]: CFrame } = { Body = body }
	local grips: { [string]: Vector3 } = {}
	for name, arm in current.arms do
		-- Directions visées (repère du corps, x vers l'extérieur) : bras puis avant-bras, mêlées selon la poussée
		local function aimed(low: Vector3, high: Vector3): Vector3
			local d = low:Lerp(high, press)
			return Vector3.new(d.X * arm.side, d.Y, d.Z).Unit
		end
		local upperRot = aim((arm.elbow - arm.shoulder).Unit, aimed(LOW_UPPER, HIGH_UPPER))
		local upper = body * CFrame.new(arm.shoulder) * upperRot * CFrame.new(-arm.shoulder)
		local elbow = upper * arm.elbow
		local restFore = upper:VectorToWorldSpace((arm.grip - arm.elbow).Unit)
		local foreRot = aim(restFore, body:VectorToWorldSpace(aimed(LOW_FORE, HIGH_FORE)))
		local fore = CFrame.new(elbow) * foreRot * CFrame.new(-elbow) * upper
		transforms[name .. "Upper"] = upper
		transforms[name .. "Fore"] = fore
		grips[name] = fore * arm.grip
	end
	for _, piece in current.pieces do
		piece.part.CFrame = (transforms[piece.role] or body) * piece.rest
	end

	-- La barre passe par les deux mains ; ses bouts plongent sous le poids et vibrent
	whip = math.max(0, whip - dt * 2.2)
	local center = (grips.Right + grips.Left) / 2
	local axis = grips.Right - grips.Left
	axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.xAxis
	local back = axis:Cross(Vector3.yAxis)
	back = if back.Magnitude > 1e-3 then back.Unit else Vector3.zAxis
	local frameCF = CFrame.fromMatrix(center, axis, back:Cross(axis))
	local hand = (grips.Right - grips.Left).Magnitude / 2
	local half = settings.BarLength / 2
	local bend = settings.BarBend * (platesShown / settings.Plates) * (1 + 0.35 * math.sin(t * 26) * whip)
	local function sag(x: number): number
		local outside = math.max(0, math.abs(x) - hand) / math.max(half - hand, 0.1)
		return -bend * outside * outside
	end
	local function slope(x: number): number
		local h = 0.05
		return (sag(x + h) - sag(x - h)) / (2 * h)
	end
	local count = #current.bar
	for index, segment in current.bar do
		local x0 = -half + (index - 1) * settings.BarLength / count
		local x1 = -half + index * settings.BarLength / count
		local p0, p1 = Vector3.new(x0, sag(x0), 0), Vector3.new(x1, sag(x1), 0)
		local length = (p1 - p0).Magnitude
		segment.Size = Vector3.new(length + 0.05, 0.42, 0.42)
		segment.CFrame = frameCF * CFrame.new((p0 + p1) / 2) * CFrame.Angles(0, 0, math.atan2(p1.Y - p0.Y, p1.X - p0.X))
	end
	for index, plate in current.plates do
		local order = (index - 1) % settings.Plates + 1
		local visible = order <= platesShown
		if visible and not plate.shownAt then
			plate.shownAt = t
		end
		-- Il arrive en grossissant (petit rebond)
		local age = if plate.shownAt then t - plate.shownAt else 0
		local pop = if visible then math.min(1, age / 0.18) else 0
		local over = if visible and age < 0.35 then 1 + math.sin(math.min(age / 0.35, 1) * math.pi) * 0.25 else 1
		local d = plate.diameter * pop * over
		plate.part.Transparency = if visible then 0 else 1
		plate.part.Size = Vector3.new(0.5, math.max(d, 0.05), math.max(d, 0.05))
		local x = plate.x
		plate.part.CFrame = frameCF * CFrame.new(x, sag(x), 0) * CFrame.Angles(0, 0, math.atan(slope(x)))
	end

	-- Sueur : chute avec gravité, disparaît
	for index = #drops, 1, -1 do
		local drop = drops[index]
		drop.age += dt
		drop.velocity += Vector3.new(0, -22 * dt, 0)
		drop.part.CFrame += drop.velocity * dt
		drop.part.Transparency = math.min(1, 0.15 + drop.age * 1.2)
		if drop.age > 0.75 then
			drop.part:Destroy()
			table.remove(drops, index)
		end
	end

	-- Caméra un peu au-dessus des yeux (la barre passe sous le visage) en trois quarts qui oscille ; secousse à la fin
	shake = math.max(0, shake - dt * 3)
	local angle = math.rad(-18 + math.sin(t * 0.4) * 8)
	local distance = 31
	local focus = Vector3.new(0, 5.8, 0)
	local jolt = Vector3.new(math.sin(t * 61), math.sin(t * 53), 0) * shake * 0.5
	camera.CFrame = CFrame.lookAt(
		focus + Vector3.new(math.sin(angle) * distance, 2.5, -math.cos(angle) * distance) + jolt,
		focus + jolt
	)
end

-- ------------------------------------------------------------------ animation de l'écran
local started = os.clock()

local beat = RunService.RenderStepped:Connect(function(dt)
	local t = os.clock() - started
	rays.Rotation += raySpeed * dt
	glowScale.Scale = 1 + math.sin(t * 2.4) * 0.05
	logoScale.Scale = 1 + math.sin(t * 2.6) * 0.03
	titleShine.Offset = Vector2.new((t * 0.5) % 2.4 - 1.2, 0)
	if rig then
		animateHero(t, dt)
	else
		local pump = math.max(0, math.sin(t * 4.2))
		placeholder.Rotation = -12 + pump * 18
	end
	weightScale.Scale += (1 - weightScale.Scale) * math.min(1, dt * 10)
	bubbleScale.Scale += (1 - bubbleScale.Scale) * math.min(1, dt * 12)
end)

-- ------------------------------------------------------------------ textes et réglages (dès que Shared arrive)
local shared = ReplicatedStorage:WaitForChild("Shared")
local Texts = require(shared:WaitForChild("Config"):WaitForChild("Texts")) :: any
local Balance = require(shared.Config:WaitForChild("Balance")) :: any
local Format = require(shared:WaitForChild("Format")) :: any
local LOADING = Balance.Loading
settings = LOADING
raySpeed = LOADING.RaySpeed
addRays(LOADING.Rays)
title.Text = Texts.Get("Loading.Title")
logoShadow.Text = title.Text
subtitle.Text = Texts.Get("Loading.Subtitle")
skip.Text = Texts.Get("Loading.Skip")
mogged.Text = Texts.Get("Loading.Mogged")

local function showWeight()
	local kilos = 20 + (LOADING.MaxWeight - 20) * platesShown / LOADING.Plates
	weight.Text = Texts.Get("Loading.Weight", { weight = Format.Short(math.floor(kilos)) })
end
showWeight()
onRep = function()
	sweat()
end
local function onPlate()
	showWeight()
	weightScale.Scale = 1.4
end

task.spawn(function()
	local ok, built = pcall(buildHero)
	if ok and built then
		placeholder.Visible = false
	elseif not ok then
		warn("[Loading] GOD MOGGER indisponible :", built)
	end
end)

local tipIndex = math.random(1, LOADING.Tips)
local function showTip()
	tip.Text = Texts.Get(`Loading.Tip.{tipIndex}`)
	bubbleScale.Scale = 0.85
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

-- Part : barre verrouillée au-dessus de la tête, « MOGGED! » qui éclate, flash, tout s'efface
local function finish()
	if done then
		return
	end
	done = true
	shown = 1
	fill.Size = UDim2.fromScale(1, 1)
	progressText.Text = Texts.Get("Loading.Ready")
	skip.Visible = false
	if rig then
		local pose = Instance.new("NumberValue")
		pose.Changed:Connect(function(value)
			lock = value
		end)
		TweenService:Create(pose, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
			:Play()
	end
	burst.Visible = true
	shake = 1
	TweenService:Create(burstScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	task.wait(LOADING.FinishHold)
	flash.BackgroundTransparency = 0.15
	local fade = TweenInfo.new(LOADING.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(burstScale, fade, { Scale = 1.6 }):Play()
	TweenService:Create(root, fade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(viewport, fade, { ImageTransparency = 1 }):Play()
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

local maxQueue = 1
while not done do
	local dt = task.wait()
	-- Rotation du téléphone pendant le chargement (au cas où le signal de taille arrive en retard)
	if root.AbsoluteSize ~= laidOut then
		layout()
	end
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
	-- Disques : un de plus de chaque côté à chaque palier
	local wanted = math.floor(shown * LOADING.Plates + 1e-3)
	if wanted > platesShown then
		platesShown = wanted
		whip = 1.4
		onPlate()
	end
	fill.Size = UDim2.fromScale(math.max(shown, 0.02), 1)
	progressText.Text = Texts.Get("Loading.Progress", { percent = math.floor(shown * 100) })
	if elapsed >= LOADING.SkipAfter then
		skip.Visible = true
	end
	if (ready() and elapsed >= LOADING.MinTime) or elapsed >= LOADING.MaxTime then
		finish()
	end
end
