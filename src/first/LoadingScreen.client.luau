-- Écran de chargement (ReplicatedFirst, refait le 08/12/2026) : remplace celui de Roblox dès la première image.
-- À gauche, le GOD MOGGER en 3D (le vrai modèle du jeu, monté par Outfit.Build dans un ViewportFrame) sur un podium :
-- il enchaîne des curls alternés avec deux haltères (montée rapide, contraction, descente contrôlée), transpire, et
-- accélère à mesure que le chargement avance. Un compteur de répétitions saute à chaque rep. À droite : titre, barre
-- de progression en forme de barre de musculation (vraie progression : fichiers, jeu chargé, client prêt), astuces.
-- Quand tout est prêt, il fait un double biceps, puis l'écran s'efface. Bouton « Skip » de secours.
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
local TOP = Color3.fromRGB(46, 18, 84)
local BOTTOM = Color3.fromRGB(255, 120, 40)
local GOLD = Color3.fromRGB(255, 214, 90)
local DEEP = Color3.fromRGB(30, 10, 50)
local CREAM = Color3.fromRGB(255, 236, 200)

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

-- Rayons qui tournent derrière le héros (bandes claires qui s'effacent vers le bord)
local rays = Instance.new("Frame")
rays.AnchorPoint = Vector2.new(0.5, 0.5)
rays.Position = UDim2.fromScale(0.3, 0.5)
rays.Size = UDim2.fromScale(2.4, 2.4)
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
		ray.BackgroundColor3 = CREAM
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

-- Contenu : un cadre qui garde ses proportions (téléphone en paysage, tablette, PC, télé)
local content = Instance.new("Frame")
content.AnchorPoint = Vector2.new(0.5, 0.5)
content.Position = UDim2.fromScale(0.5, 0.5)
content.Size = UDim2.fromScale(0.94, 0.9)
content.BackgroundTransparency = 1
content.Parent = root
local ratio = Instance.new("UIAspectRatioConstraint")
ratio.AspectRatio = 1.6
ratio.Parent = content

local function label(
	name: string,
	parent: Instance,
	size: UDim2,
	position: UDim2,
	color: Color3,
	stroke: number?
): TextLabel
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
		outline.Color = DEEP
		outline.Parent = text
	end
	text.Parent = parent
	return text
end

local function circle(parent: Instance, size: number, y: number, color: Color3, transparency: number): Frame
	local disc = Instance.new("Frame")
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, y)
	disc.Size = UDim2.fromScale(size, size)
	disc.SizeConstraint = Enum.SizeConstraint.RelativeXX
	disc.BackgroundColor3 = color
	disc.BackgroundTransparency = transparency
	disc.BorderSizePixel = 0
	Instance.new("UICorner", disc).CornerRadius = UDim.new(1, 0)
	disc.Parent = parent
	return disc
end

-- ------------------------------------------------------------------ héros (colonne de gauche)
local hero = Instance.new("Frame")
hero.Name = "Hero"
hero.AnchorPoint = Vector2.new(0.5, 0.5)
hero.Position = UDim2.fromScale(0.28, 0.5)
hero.Size = UDim2.fromScale(0.56, 1)
hero.BackgroundTransparency = 1
hero.Parent = content
-- Halo de projecteur derrière lui (disques de plus en plus opaques vers le centre)
local halo = Instance.new("Frame")
halo.BackgroundTransparency = 1
halo.Size = UDim2.fromScale(1, 1)
halo.Parent = hero
circle(halo, 1.05, 0.5, CREAM, 0.9)
circle(halo, 0.8, 0.5, CREAM, 0.86)
circle(halo, 0.55, 0.5, Color3.fromRGB(255, 245, 225), 0.82)
local haloScale = Instance.new("UIScale")
haloScale.Parent = halo

local viewport = Instance.new("ViewportFrame")
viewport.Name = "GodMogger"
viewport.Size = UDim2.fromScale(1, 1)
viewport.BackgroundTransparency = 1
viewport.Ambient = Color3.fromRGB(150, 135, 170)
viewport.LightColor = Color3.fromRGB(255, 240, 220)
viewport.LightDirection = Vector3.new(-0.6, -0.9, 0.8)
viewport.Parent = hero
local camera = Instance.new("Camera")
camera.FieldOfView = 30
camera.Parent = viewport
viewport.CurrentCamera = camera

-- En attendant le modèle : un 💪 qui fléchit
local placeholder = label("Flex", hero, UDim2.fromScale(0.45, 0.3), UDim2.fromScale(0.5, 0.5), Color3.new(1, 1, 1))
placeholder.Text = "💪"

-- Compteur de répétitions (saute à chaque rep)
local reps = label("Reps", hero, UDim2.fromScale(0.55, 0.1), UDim2.fromScale(0.5, 0.07), GOLD, 3)
reps.Rotation = -4
local repsScale = Instance.new("UIScale")
repsScale.Parent = reps

-- ------------------------------------------------------------------ titre et progression (colonne de droite)
local COLUMN = 0.77
local title = label("Title", content, UDim2.fromScale(0.44, 0.2), UDim2.fromScale(COLUMN, 0.2), GOLD, 4)
local titleScale = Instance.new("UIScale")
titleScale.Parent = title
local subtitle =
	label("Subtitle", content, UDim2.fromScale(0.42, 0.08), UDim2.fromScale(COLUMN, 0.35), Color3.new(1, 1, 1), 2.5)

-- Barre de progression en barre de musculation : la barre se remplit d'or, un disque à chaque bout
local track = Instance.new("Frame")
track.AnchorPoint = Vector2.new(0.5, 0.5)
track.Position = UDim2.fromScale(COLUMN, 0.54)
track.Size = UDim2.fromScale(0.34, 0.05)
track.BackgroundColor3 = DEEP
track.BackgroundTransparency = 0.3
track.BorderSizePixel = 0
track.Parent = content
Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
local trackStroke = Instance.new("UIStroke")
trackStroke.Thickness = 2.5
trackStroke.Color = CREAM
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
-- Reflet qui glisse le long de la partie remplie
local shine = Instance.new("Frame")
shine.Size = UDim2.fromScale(0.25, 1)
shine.BackgroundColor3 = Color3.new(1, 1, 1)
shine.BackgroundTransparency = 0.55
shine.BorderSizePixel = 0
shine.Parent = fill
Instance.new("UICorner", shine).CornerRadius = UDim.new(1, 0)
fill.ClipsDescendants = true

local function plate(side: number)
	local outer = Instance.new("Frame")
	outer.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5)
	outer.Position = UDim2.fromScale(if side < 0 then 0 else 1, 0.5)
	outer.Size = UDim2.fromScale(0.07, 3.2)
	outer.BackgroundColor3 = Color3.fromRGB(45, 40, 60)
	outer.BorderSizePixel = 0
	outer.Parent = track
	Instance.new("UICorner", outer).CornerRadius = UDim.new(0.35, 0)
	local rim = Instance.new("UIStroke")
	rim.Thickness = 2.5
	rim.Color = GOLD
	rim.Parent = outer
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5)
	inner.Size = UDim2.fromScale(0.6, 0.62)
	inner.BackgroundColor3 = Color3.fromRGB(70, 62, 90)
	inner.BorderSizePixel = 0
	inner.Parent = outer
	Instance.new("UICorner", inner).CornerRadius = UDim.new(0.35, 0)
	-- Le petit disque est à l'extérieur du gros
	inner.Position = UDim2.fromScale(if side < 0 then -0.05 else 1.05, 0.5)
end
plate(-1)
plate(1)

local progressText =
	label("Progress", content, UDim2.fromScale(0.36, 0.06), UDim2.fromScale(COLUMN, 0.65), Color3.new(1, 1, 1), 1.5)
local tip = label(
	"Tip",
	content,
	UDim2.fromScale(0.42, 0.17),
	UDim2.fromScale(COLUMN, 0.84),
	Color3.fromRGB(255, 240, 220),
	1.5
)
tip.TextWrapped = true

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -16, 1, -16)
skip.Size = UDim2.fromOffset(120, 48)
skip.BackgroundColor3 = DEEP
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

-- Mise en page : paysage (héros à gauche, textes à droite) ou portrait (héros en haut, textes dessous). Le jeu se
-- joue dans les deux sens sur téléphone (StarterGui.ScreenOrientation = Sensor).
type Slot = { position: UDim2, size: UDim2 }
local LAYOUTS: { [string]: { ratio: number, rays: UDim2, items: { [GuiObject]: Slot } } } = {
	Landscape = {
		ratio = 1.6,
		rays = UDim2.fromScale(0.3, 0.5),
		items = {
			[hero] = { position = UDim2.fromScale(0.28, 0.5), size = UDim2.fromScale(0.56, 1) },
			[title] = { position = UDim2.fromScale(0.77, 0.2), size = UDim2.fromScale(0.44, 0.2) },
			[subtitle] = { position = UDim2.fromScale(0.77, 0.35), size = UDim2.fromScale(0.42, 0.08) },
			[track] = { position = UDim2.fromScale(0.77, 0.54), size = UDim2.fromScale(0.34, 0.05) },
			[progressText] = { position = UDim2.fromScale(0.77, 0.65), size = UDim2.fromScale(0.36, 0.06) },
			[tip] = { position = UDim2.fromScale(0.77, 0.84), size = UDim2.fromScale(0.42, 0.17) },
		},
	},
	Portrait = {
		ratio = 0.56,
		rays = UDim2.fromScale(0.5, 0.3),
		items = {
			[hero] = { position = UDim2.fromScale(0.5, 0.29), size = UDim2.fromScale(1, 0.56) },
			[title] = { position = UDim2.fromScale(0.5, 0.62), size = UDim2.fromScale(0.92, 0.09) },
			[subtitle] = { position = UDim2.fromScale(0.5, 0.69), size = UDim2.fromScale(0.86, 0.04) },
			[track] = { position = UDim2.fromScale(0.5, 0.765), size = UDim2.fromScale(0.68, 0.026) },
			[progressText] = { position = UDim2.fromScale(0.5, 0.82), size = UDim2.fromScale(0.7, 0.032) },
			[tip] = { position = UDim2.fromScale(0.5, 0.91), size = UDim2.fromScale(0.92, 0.09) },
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
	for item, slot in mode.items do
		item.Position = slot.position
		item.Size = slot.size
	end
end
layout()
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

-- ------------------------------------------------------------------ le GOD MOGGER qui fait ses curls
type Piece = { part: BasePart, rest: CFrame, role: string }
type Drop = { part: BasePart, velocity: Vector3, age: number }
type Arm = { shoulder: Vector3, elbow: Vector3, side: number }

local rig: { pieces: { Piece }, arms: { [string]: Arm }, head: Vector3, model: Model }? = nil
local drops: { Drop } = {}
local phase = 0 -- avancement des curls (1 = un cycle complet : un curl de chaque bras)
local flex = 0 -- 0 : curls, 1 : double biceps (fin du chargement)
local repCount = 0
local shown = 0 -- progression affichée (lissée)
local done = false
local raySpeed = 6
local settings: any = nil
local onRep: (() -> ())? = nil
local lastBody = CFrame.new() -- repère du corps à la dernière image (départ des gouttes de sueur)

local ROLE_OF = {
	RightUpperArm = "RightUpper",
	RightLowerArm = "RightFore",
	RightHand = "RightFore",
	LeftUpperArm = "LeftUpper",
	LeftLowerArm = "LeftFore",
	LeftHand = "LeftFore",
}

local function newPart(
	model: Model,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	role: string
)
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("Role", role)
	part.Parent = model
	return part
end

-- Haltère dans la main (poignée de gauche à droite, disques dorés de part et d'autre de la main)
local function dumbbell(model: Model, grip: Vector3, role: string)
	local chrome = Color3.fromRGB(205, 205, 215)
	local gold = Color3.fromRGB(255, 196, 60)
	local iron = Color3.fromRGB(45, 40, 60)
	local cylinder = Enum.PartType.Cylinder
	newPart(model, cylinder, Vector3.new(2.6, 0.32, 0.32), CFrame.new(grip), chrome, Enum.Material.Metal, role)
	for _, side in { -1, 1 } do
		newPart(
			model,
			cylinder,
			Vector3.new(0.34, 1.7, 1.7),
			CFrame.new(grip + Vector3.new(side * 0.95, 0, 0)),
			gold,
			Enum.Material.Metal,
			role
		)
		newPart(
			model,
			cylinder,
			Vector3.new(0.22, 1.25, 1.25),
			CFrame.new(grip + Vector3.new(side * 1.2, 0, 0)),
			iron,
			Enum.Material.Metal,
			role
		)
		newPart(
			model,
			cylinder,
			Vector3.new(0.12, 0.5, 0.5),
			CFrame.new(grip + Vector3.new(side * 1.33, 0, 0)),
			chrome,
			Enum.Material.Metal,
			role
		)
	end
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
	local model = Outfit.Build("GodMogger", settings.HeroItems, { look = look }) :: Model?
	if not model or not skeleton then
		return false
	end
	-- Articulations, depuis le squelette : épaule en haut du bras, coude entre bras et avant-bras
	local arms: { [string]: Arm } = {}
	for name, side in { Right = 1, Left = -1 } do
		local upper = skeleton[name .. "UpperArm"]
		local lower = skeleton[name .. "LowerArm"]
		local hand = skeleton[name .. "Hand"]
		local span = upper.Y - lower.Y
		arms[name] = {
			shoulder = upper + Vector3.new(0, span * 0.8, 0),
			elbow = upper - Vector3.new(0, span * 0.67, 0),
			side = side,
		}
		-- La poignée dans la paume : au centre de la main modélisée (plus basse que l'os de la main)
		local grip = hand
		for _, item in model:GetChildren() do
			if item:IsA("BasePart") and item:GetAttribute("BodyPart") == name .. "Hand" then
				grip = item.Position
				break
			end
		end
		dumbbell(model, grip, name .. "Fore")
	end
	-- Podium sous ses pieds
	newPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.5, 9.4, 9.4),
		CFrame.new(0, -0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
		GOLD,
		Enum.Material.SmoothPlastic,
		"Static"
	)
	newPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.55, 8.6, 8.6),
		CFrame.new(0, -0.22, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(70, 35, 110),
		Enum.Material.SmoothPlastic,
		"Static"
	)

	local pieces: { Piece } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			local bodyPart = item:GetAttribute("BodyPart")
			local role = item:GetAttribute("Role") or (if bodyPart then ROLE_OF[bodyPart] else nil) or "Body"
			if role ~= "Static" then
				table.insert(pieces, { part = item, rest = item.CFrame, role = role })
			end
			item.CastShadow = false
		end
	end
	model.Parent = viewport
	rig = { pieces = pieces, arms = arms, head = skeleton.Head, model = model }
	return true
end

-- Angle du coude pendant un curl, selon l'avancement u (0 → 1) : montée franche, contraction, descente contrôlée
local function curlAngle(u: number, top: number): number
	local function smooth(x: number): number
		x = math.clamp(x, 0, 1)
		return x * x * (3 - 2 * x)
	end
	if u < 0.36 then
		return top * smooth(u / 0.36)
	elseif u < 0.5 then
		return top * (1 - math.sin((u - 0.36) / 0.14 * math.pi) * 0.04)
	end
	return top * (1 - smooth((u - 0.5) / 0.5))
end

-- Gouttes de sueur qui jaillissent du front en haut d'une rep
local function sweat()
	local current = rig
	local body = lastBody
	if not current then
		return
	end
	for _ = 1, 2 do
		local side = if math.random() < 0.5 then -1 else 1
		local start = body * (current.head + Vector3.new(side * 0.55, 0.35, -0.55))
		local part = newPart(
			current.model,
			Enum.PartType.Ball,
			Vector3.new(0.28, 0.28, 0.28),
			CFrame.new(start),
			Color3.fromRGB(140, 210, 255),
			Enum.Material.Glass,
			"Fx"
		)
		part.Transparency = 0.15
		table.insert(drops, {
			part = part,
			velocity = Vector3.new(side * (2 + math.random() * 2), 4 + math.random() * 2, -1 - math.random()),
			age = 0,
		})
	end
end

local lastU = { Right = 0, Left = 0.5 }

local function animateHero(t: number, dt: number)
	local current = rig
	if not current or not settings then
		return
	end
	-- Les curls accélèrent avec le chargement (comme les séries du jeu, D143)
	local speed = (1 + settings.CurlSpeedup * shown) * math.max(0, 1 - flex)
	phase += dt / settings.CurlTime * speed
	local top = math.rad(settings.CurlAngle)
	local flareAngle = math.rad(settings.CurlFlare)
	local angles = {}
	for name, offset in { Right = 0, Left = 0.5 } do
		local u = (phase + offset) % 1
		angles[name] = curlAngle(u, top)
		-- Une rep : le bras vient d'atteindre le haut
		if lastU[name] < 0.36 and u >= 0.36 and flex == 0 then
			repCount += 1
			if onRep then
				onRep()
			end
		end
		lastU[name] = u
	end
	-- Le corps suit l'effort : léger recul du buste et bascule vers le bras qui monte, petit rebond
	local effortR, effortL = angles.Right / top, angles.Left / top
	local lean = -math.rad(2.5) * math.max(effortR, effortL) * (1 - flex)
	local roll = math.rad(3) * (effortR - effortL) * (1 - flex)
	local bob = math.sin(t * 2.4) * 0.06 + flex * 0.05 * math.sin(t * 40) -- pendant le double biceps : ça tremble
	local body = CFrame.new(0, bob, 0) * CFrame.Angles(lean, 0, roll)
	lastBody = body

	local transforms: { [string]: CFrame } = { Body = body }
	for name, arm in current.arms do
		-- Curl : l'avant-bras tourne autour du coude vers l'avant, l'épaule avance un peu (vraie triche de curl)
		-- L'avant-bras monte un peu vers l'extérieur (sinon l'haltère rentre dans ce torse énorme) et le bras s'écarte
		local effort = angles[name] / top
		local curlUpper = CFrame.Angles(angles[name] * 0.12, 0, math.rad(4 + 4 * effort) * arm.side)
		local flare = CFrame.Angles(0, -flareAngle * arm.side, 0)
		local curlFore = flare * CFrame.Angles(angles[name], 0, 0) * flare:Inverse()
		-- Double biceps : bras à l'horizontale sur le côté, avant-bras dressés
		local flexUpper = CFrame.Angles(0, -math.rad(12) * arm.side, math.rad(85) * arm.side)
		local flexFore = CFrame.Angles(0, 0, math.rad(100) * arm.side)
		local upperRot = curlUpper:Lerp(flexUpper, flex)
		local foreRot = curlFore:Lerp(flexFore, flex)
		local upper = body * CFrame.new(arm.shoulder) * upperRot * CFrame.new(-arm.shoulder)
		transforms[name .. "Upper"] = upper
		transforms[name .. "Fore"] = upper * CFrame.new(arm.elbow) * foreRot * CFrame.new(-arm.elbow)
	end
	for _, piece in current.pieces do
		if piece.role ~= "Fx" then
			piece.part.CFrame = (transforms[piece.role] or body) * piece.rest
		end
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
	-- Caméra en trois quarts qui tourne doucement ; elle recule pour le double biceps (bras écartés)
	local angle = math.rad(22 + math.sin(t * 0.45) * 10)
	local distance = 24.5 + flex * 3.5
	local focus = Vector3.new(0, 4.1 + flex * 0.6, 0)
	camera.CFrame =
		CFrame.lookAt(focus + Vector3.new(math.sin(angle) * distance, 2.2, -math.cos(angle) * distance), focus)
end

-- ------------------------------------------------------------------ animation de l'écran
local started = os.clock()

local beat = RunService.RenderStepped:Connect(function(dt)
	local t = os.clock() - started
	rays.Rotation += raySpeed * dt
	haloScale.Scale = 1 + math.sin(t * 2.4) * 0.04
	titleScale.Scale = 1 + math.sin(t * 2.6) * 0.035
	-- Reflet qui glisse sur la barre
	shine.Position = UDim2.fromScale((t * 0.6) % 1.6 - 0.3, 0)
	if rig then
		animateHero(t, dt)
	else
		local pump = math.max(0, math.sin(t * 4.2))
		placeholder.Rotation = -12 + pump * 18
		placeholder.Size = UDim2.fromScale(0.45 + pump * 0.05, 0.3 + pump * 0.04)
	end
	repsScale.Scale += (1 - repsScale.Scale) * math.min(1, dt * 10)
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
subtitle.Text = Texts.Get("Loading.Subtitle")
skip.Text = Texts.Get("Loading.Skip")

onRep = function()
	reps.Text = Texts.Get("Loading.Reps", { count = Format.Short(repCount) })
	repsScale.Scale = 1.35
	sweat()
end

task.spawn(function()
	local ok, built = pcall(buildHero)
	if ok and built then
		placeholder.Visible = false
		reps.Text = Texts.Get("Loading.Reps", { count = Format.Short(repCount) })
	elseif not ok then
		warn("[Loading] GOD MOGGER indisponible :", built)
	end
end)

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

-- Part : double biceps, le titre grossit, tout s'efface, puis l'écran est détruit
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
			flex = value
		end)
		TweenService:Create(pose, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
			:Play()
		task.wait(LOADING.FlexHold)
	else
		task.wait(0.35)
	end
	local fade = TweenInfo.new(LOADING.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(titleScale, fade, { Scale = 1.35 }):Play()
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
	fill.Size = UDim2.fromScale(math.max(shown, 0.02), 1)
	progressText.Text = Texts.Get("Loading.Progress", { percent = math.floor(shown * 100) })
	if elapsed >= LOADING.SkipAfter then
		skip.Visible = true
	end
	if (ready() and elapsed >= LOADING.MinTime) or elapsed >= LOADING.MaxTime then
		finish()
	end
end
