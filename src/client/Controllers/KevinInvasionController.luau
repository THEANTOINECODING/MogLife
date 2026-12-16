-- Invasion de Kevins côté client (D139, Config/Events.luau KevinInvasion). Le serveur place les Kevins (modèle à
-- squelette, tag EventKevin) et tire leurs poses (attributs PoseStart / PoseEnd / PoseId, heure serveur) ; chaque
-- client joue le spectacle à partir de ces attributs :
-- - un Kevin tombe du ciel, se dandine, se prépare (accroupi, poings serrés, il tremble, l'anneau au sol se remplit
--   de jaune) puis prend une pose ridicule (double biceps, crabe, biceps et main sur la hanche, dab) : l'anneau
--   devient vert et « NOW! » s'affiche au-dessus de lui quand on est à portée ;
-- - moggé, il s'envole en tournoyant ; à l'arrivée du King, les petits s'enfuient en agitant les bras ;
-- - King Kevin : géant, couronne d'or, barre de points de vie, il encaisse chaque mog.
-- Le gros bouton MOG (touche F, ou Y à la manette) n'envoie qu'une demande ; le serveur décide (KevinMog).
-- Heartbeat (et non RenderStepped) : les animations continuent même quand l'image n'est pas redessinée.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Events = require(ReplicatedStorage.Shared.Config.Events)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BossRig = require(script.Parent.Parent.BossFights.BossRig)
local Ui = require(script.Parent.Parent.Ui)

local CFG = Events.KevinInvasion
local KING = CFG.King
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local IDLE_RING = Color3.fromRGB(235, 235, 245)
local CHARGE_RING = Color3.fromRGB(255, 205, 40)
local POSE_RING = Color3.fromRGB(70, 255, 110)
local GOLD = Color3.fromRGB(255, 200, 40)
local MISS_RED = Color3.fromRGB(235, 50, 50)
local DROP_TIME = 0.75 -- secondes de chute depuis le ciel
local DROP_HEIGHT = 34
local ANIMATE_DISTANCE = 170 -- au-delà, le squelette n'est pas animé (téléphone)
local MOG_KEYS = { Enum.KeyCode.F, Enum.KeyCode.ButtonY }

local player = Players.LocalPlayer

local EventController
local SoundController
local UIController

type Entry = {
	model: Model,
	body: BasePart,
	rig: BossRig.BossRig?,
	base: CFrame, -- là où le serveur l'a posé (debout)
	scale: number,
	king: boolean,
	seed: number,
	ring: Part,
	cue: BillboardGui,
	cueScale: UIScale,
	sparks: ParticleEmitter,
	landed: boolean,
	posing: boolean, -- dans sa pose (pour l'étincelle de début)
	state: string,
	stateAt: number, -- os.clock du changement d'état (envol, fuite)
	spin: Vector3,
	flash: Highlight?,
	crown: { BasePart },
	hpFill: Frame?,
	hpLabel: TextLabel?,
}

local entries: { [Model]: Entry } = {}
local fxFolder: Folder
local gui: ScreenGui
local mogButton: TextButton
local mogScale: UIScale
local mogShade: Frame
local hintLabel: TextLabel
local cooldownUntil = 0
local cooldownLength = 1
local shakeUntil = 0
local popAt = 0
local active = false -- une Invasion de Kevins est en cours

local KevinInvasionController = {}

-- ------------------------------------------------------------------ outils

local function fxPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = props.Parent or fxFolder
	return part
end

local function near(position: Vector3, distance: number): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < distance
end

local function myRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Distance à plat entre le joueur et un Kevin (math.huge sans personnage)
local function flatDistance(entry: Entry): number
	local root = myRoot()
	if not root then
		return math.huge
	end
	return ((entry.base.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
end

local function reachOf(entry: Entry): number
	return if entry.king then KING.Reach else CFG.MogReach
end

-- Gerbe d'étincelles et de fumée (Kevin moggé, atterrissage)
local function puff(position: Vector3, color: Color3, size: number, sparks: number)
	local anchor = fxPart({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.Color = ColorSequence.new(Color3.fromRGB(240, 235, 225))
	smoke.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 1.5), NumberSequenceKeypoint.new(1, size * 4) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.5, 0.9)
	smoke.Speed = NumberRange.new(6 * size, 12 * size)
	smoke.SpreadAngle = Vector2.new(180, 20)
	smoke.Drag = 4
	smoke.Rate = 0
	smoke.Parent = anchor
	smoke:Emit(math.floor(12 * size))
	if sparks > 0 then
		local glitter = Instance.new("ParticleEmitter")
		glitter.Texture = SPARKLE
		glitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
		glitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
		glitter.Lifetime = NumberRange.new(0.6, 1.1)
		glitter.Speed = NumberRange.new(12 * size, 26 * size)
		glitter.SpreadAngle = Vector2.new(180, 180)
		glitter.Acceleration = Vector3.new(0, -30, 0)
		glitter.LightEmission = 1
		glitter.Rate = 0
		glitter.Parent = anchor
		glitter:Emit(sparks)
	end
	Debris:AddItem(anchor, 1.6)
end

-- Texte qui jaillit au-dessus d'un point et s'efface (« MOGGED! », « +12 💵 », « TOO EARLY! »)
local function floatText(position: Vector3, text: string, color: Color3, size: number)
	local anchor = fxPart({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local billboard = Ui.create("BillboardGui", {
		Size = UDim2.fromOffset(220 * size, 60 * size),
		LightInfluence = 0,
		AlwaysOnTop = true,
		MaxDistance = 160,
		Adornee = anchor,
		Parent = anchor,
	})
	local label = Ui.label({ Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color, Parent = billboard })
	label.TextStrokeTransparency = 0
	local scale = Ui.create("UIScale", { Scale = 0.2, Parent = label })
	local start = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - start
		if t > 1.2 or not anchor.Parent then
			connection:Disconnect()
			anchor:Destroy()
			return
		end
		local pop = math.min(t / 0.15, 1)
		scale.Scale = 0.2 + pop * 1.1 - math.max(t - 0.15, 0) * 0.3
		billboard.StudsOffsetWorldSpace = Vector3.new(0, t * 3, 0)
		label.TextTransparency = math.clamp((t - 0.8) / 0.4, 0, 1)
		label.TextStrokeTransparency = label.TextTransparency
	end)
end

-- ------------------------------------------------------------------ poses

-- Une pose : où vont les mains (repère du Kevin : sa droite, le haut, devant lui, en longueurs de bras) et vers où
-- pointent les coudes, plus une inclinaison du buste et de la tête
type Pose = {
	right: Vector3,
	rightBend: Vector3,
	left: Vector3,
	leftBend: Vector3,
	torso: CFrame,
	head: CFrame,
}

local POSES: { Pose } = {
	-- Double biceps : coudes à hauteur d'épaules, poings près des oreilles
	{
		right = Vector3.new(0.55, 0.55, 0.05),
		rightBend = Vector3.new(1, -0.3, 0),
		left = Vector3.new(-0.55, 0.55, 0.05),
		leftBend = Vector3.new(-1, -0.3, 0),
		torso = CFrame.Angles(0.12, 0, 0),
		head = CFrame.Angles(0.25, 0, 0),
	},
	-- Le crabe : penché en avant, poings serrés devant le ventre, coudes écartés
	{
		right = Vector3.new(0.12, -0.55, 0.55),
		rightBend = Vector3.new(1, 0.4, 0.2),
		left = Vector3.new(-0.12, -0.55, 0.55),
		leftBend = Vector3.new(-1, 0.4, 0.2),
		torso = CFrame.Angles(-0.35, 0, 0),
		head = CFrame.Angles(0.35, 0, 0),
	},
	-- Un biceps, l'autre main sur la hanche, tête qui admire le muscle
	{
		right = Vector3.new(0.55, 0.6, 0),
		rightBend = Vector3.new(1, -0.4, 0),
		left = Vector3.new(-0.5, -0.75, -0.05),
		leftBend = Vector3.new(-1, 0.1, 0.3),
		torso = CFrame.Angles(0, -0.25, 0.12),
		head = CFrame.Angles(0.1, -0.7, 0),
	},
	-- Le dab
	{
		right = Vector3.new(0.75, 0.6, 0.2),
		rightBend = Vector3.new(1, 0.6, 0),
		left = Vector3.new(0.35, 0.35, 0.55),
		leftBend = Vector3.new(-0.6, 0.7, 0.4),
		torso = CFrame.Angles(-0.1, 0.25, -0.15),
		head = CFrame.Angles(-0.45, 0.35, 0.3),
	},
}

-- Préparation : accroupi, poings serrés devant le ventre
local CHARGE_POSE: Pose = {
	right = Vector3.new(0.25, -0.5, 0.35),
	rightBend = Vector3.new(1, -0.2, 0),
	left = Vector3.new(-0.25, -0.5, 0.35),
	leftBend = Vector3.new(-1, -0.2, 0),
	torso = CFrame.Angles(-0.2, 0, 0),
	head = CFrame.Angles(-0.1, 0, 0),
}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Poids de la préparation et de la pose à l'instant `now` (heure serveur)
local function phaseOf(entry: Entry, now: number): (number, number, number?)
	local poseStart = entry.model:GetAttribute("PoseStart")
	local poseEnd = entry.model:GetAttribute("PoseEnd")
	if typeof(poseStart) ~= "number" or typeof(poseEnd) ~= "number" then
		return 0, 0, nil
	end
	local charge = if entry.king then KING.Charge else CFG.Charge
	local chargeW = smooth((now - (poseStart - charge)) / charge) * (1 - smooth((now - poseStart) / 0.12))
	local poseW = smooth((now - poseStart) / 0.12) * (1 - smooth((now - poseEnd) / 0.25))
	return chargeW, poseW, poseStart
end

-- Squelette : repos qui se dandine, préparation, pose (mélangées), regard vers le joueur
local function animateRig(entry: Entry, chargeW: number, poseW: number, now: number)
	local rig = entry.rig
	if not rig then
		return
	end
	rig:Clear()
	local t = now + entry.seed
	local poseId = entry.model:GetAttribute("PoseId")
	local pose = POSES[if typeof(poseId) == "number" then poseId else 1] or POSES[1]
	local sway = CFrame.Angles(math.sin(t * 2.1) * 0.05, math.sin(t * 1.3) * 0.12, math.sin(t * 1.7) * 0.06)
	local torso = sway:Lerp(CHARGE_POSE.torso, chargeW):Lerp(pose.torso, poseW)
	rig:Turn("UpperTorso", torso)
	local head = CFrame.Angles(math.sin(t * 0.9) * 0.1, math.sin(t * 0.6) * 0.3, 0)
	rig:Turn("Head", torso * head:Lerp(CHARGE_POSE.head, chargeW):Lerp(pose.head, poseW))
	local weight = chargeW + poseW
	if weight < 0.02 then
		-- Au repos : les bras pendent et se balancent un peu
		rig:Turn("RightUpperArm", torso * CFrame.Angles(math.sin(t * 2.1) * 0.15, 0, 0.12))
		rig:Turn("LeftUpperArm", torso * CFrame.Angles(-math.sin(t * 2.1) * 0.15, 0, -0.12))
		rig:Apply()
		return
	end
	local right = rig:Side()
	local up = Vector3.yAxis
	local forward = up:Cross(right) -- devant lui (le modèle regarde vers -Z)
	local function toWorld(v: Vector3): Vector3
		return right * v.X + up * v.Y + forward * v.Z
	end
	for _, side in { "Right", "Left" } do
		local key = if side == "Right" then "right" else "left"
		local bendKey = if side == "Right" then "rightBend" else "leftBend"
		local shoulder = rig:Joint(`{side}UpperArm`)
		local length = rig:ArmLength(side)
		local rest = rig:Joint(`{side}Hand`)
		local chargeTarget = shoulder + toWorld((CHARGE_POSE :: any)[key]) * length
		local poseTarget = shoulder + toWorld((pose :: any)[key]) * length
		local target = rest:Lerp(chargeTarget, chargeW):Lerp(poseTarget, poseW)
		-- Pendant la préparation, les poings tremblent
		target += Vector3.new(math.noise(t * 25, 1), math.noise(t * 25, 2), math.noise(t * 25, 3)) * 0.12 * chargeW
		local bend = toWorld((CHARGE_POSE :: any)[bendKey]):Lerp(toWorld((pose :: any)[bendKey]), poseW)
		rig:Reach(side, target, bend)
	end
	rig:Apply()
end

-- ------------------------------------------------------------------ un Kevin

local function buildCrown(entry: Entry)
	local size = entry.scale * 0.55
	local color = GOLD
	local band = fxPart({
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Metal,
		Color = color,
		Size = Vector3.new(size * 0.5, size * 1.6, size * 1.6),
	})
	table.insert(entry.crown, band)
	for index = 1, 5 do
		local spike = fxPart({
			Shape = Enum.PartType.Ball,
			Material = Enum.Material.Neon,
			Color = if index % 2 == 0 then Color3.fromRGB(255, 70, 90) else Color3.fromRGB(255, 240, 150),
			Size = Vector3.one * size * 0.42,
		})
		spike:SetAttribute("Angle", (index - 1) / 5 * math.pi * 2)
		table.insert(entry.crown, spike)
	end
end

local function buildHpBar(entry: Entry)
	local billboard = Ui.create("BillboardGui", {
		Size = UDim2.fromOffset(220, 46),
		StudsOffsetWorldSpace = Vector3.new(0, entry.body.Size.Y / 2 + 3, 0),
		LightInfluence = 0,
		AlwaysOnTop = true,
		MaxDistance = 260,
		Adornee = entry.body,
		Parent = fxFolder,
	})
	entry.hpLabel = Ui.label({
		Size = UDim2.new(1, 0, 0, 22),
		Text = "",
		TextColor3 = GOLD,
		Parent = billboard,
	})
	local track = Ui.create("Frame", {
		Position = UDim2.fromOffset(10, 26),
		Size = UDim2.new(1, -20, 0, 14),
		BackgroundColor3 = Color3.fromRGB(30, 20, 40),
		Parent = billboard,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.new(0, 0, 0), 2, 0) })
	entry.hpFill = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 70, 70),
		Parent = track,
	}, { Ui.corner(UDim.new(1, 0)), Ui.gradient(Color3.fromRGB(255, 170, 90), Color3.fromRGB(220, 30, 50)) })
	local destroyWith = entry.model.Destroying:Connect(function()
		billboard:Destroy()
	end)
	billboard.Destroying:Connect(function()
		destroyWith:Disconnect()
	end)
end

local function refreshHp(entry: Entry)
	local hp, maxHp = entry.model:GetAttribute("Hp"), entry.model:GetAttribute("MaxHp")
	if entry.hpFill and entry.hpLabel and typeof(hp) == "number" and typeof(maxHp) == "number" then
		entry.hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
		entry.hpLabel.Text = Texts.Get("Event.KevinInvasion.KingLeft", { count = math.max(hp, 0) })
	end
end

local function removeEntry(model: Model)
	local entry = entries[model]
	if not entry then
		return
	end
	entries[model] = nil
	entry.ring:Destroy()
	entry.cue:Destroy()
	for _, part in entry.crown do
		part:Destroy()
	end
	if entry.flash then
		entry.flash:Destroy()
	end
end

-- Étiquette « miniature » (gros texte cerné de noir) d'un BillboardGui
local function shoutLabel(parent: Instance): TextLabel
	local label = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = Texts.Get("Event.KevinInvasion.Now"),
		TextColor3 = POSE_RING,
		TextStrokeTransparency = 1,
		Parent = parent,
	})
	Ui.create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 3, Parent = label })
	return label
end

local function addKevin(model: Instance)
	if not model:IsA("Model") or entries[model] then
		return
	end
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not body then
		return
	end
	local king = model:GetAttribute("King") == true
	local scale = if king then KING.Scale else 1
	local ring = fxPart({
		Shape = Enum.PartType.Cylinder,
		Color = IDLE_RING,
		Transparency = 0.8,
		Size = Vector3.new(0.12, 5 * scale, 5 * scale),
	})
	local cue = Ui.create("BillboardGui", {
		Size = UDim2.fromOffset(120, 48),
		StudsOffsetWorldSpace = Vector3.new(0, body.Size.Y / 2 + 1.5 * scale, 0),
		LightInfluence = 0,
		AlwaysOnTop = true,
		MaxDistance = 90,
		Enabled = false,
		Adornee = body,
		Parent = fxFolder,
	})
	local cueLabel = shoutLabel(cue)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARKLE
	sparks.Color = ColorSequence.new(POSE_RING, Color3.new(1, 1, 1))
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8 * scale), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.5, 0.9)
	sparks.Speed = NumberRange.new(8 * scale, 16 * scale)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.LightEmission = 1
	sparks.Rate = 0
	sparks.Parent = ring
	local entry: Entry = {
		model = model,
		body = body,
		rig = BossRig.new(model),
		base = body.CFrame,
		scale = scale,
		king = king,
		seed = math.random() * 100,
		ring = ring,
		cue = cue,
		cueScale = Ui.create("UIScale", { Parent = cueLabel }),
		sparks = sparks,
		landed = false,
		posing = false,
		state = "In",
		stateAt = os.clock(),
		spin = Vector3.new(math.random() - 0.5, 1, math.random() - 0.5).Unit,
		flash = nil,
		crown = {},
		hpFill = nil,
		hpLabel = nil,
	}
	-- Arrivé pendant qu'on était ailleurs : il est déjà posé, pas de chute
	local spawnedAt = model:GetAttribute("SpawnedAt")
	if typeof(spawnedAt) ~= "number" or workspace:GetServerTimeNow() - spawnedAt > DROP_TIME then
		entry.landed = true
	end
	if king then
		buildCrown(entry)
		buildHpBar(entry)
		refreshHp(entry)
		local flash = Instance.new("Highlight")
		flash.FillColor = Color3.new(1, 1, 1)
		flash.FillTransparency = 1
		flash.OutlineColor = GOLD
		flash.OutlineTransparency = 0.2
		flash.DepthMode = Enum.HighlightDepthMode.Occluded
		flash.Adornee = model
		flash.Parent = fxFolder
		entry.flash = flash
		model:GetAttributeChangedSignal("Hp"):Connect(function()
			refreshHp(entry)
		end)
	end
	model:GetAttributeChangedSignal("State"):Connect(function()
		local state = model:GetAttribute("State")
		if typeof(state) == "string" and state ~= entry.state then
			entry.state = state
			entry.stateAt = os.clock()
			if state == "Mogged" then
				local position = entry.body.Position
				puff(position, GOLD, scale, math.floor(30 * scale))
				floatText(
					position + Vector3.new(0, body.Size.Y / 2, 0),
					Texts.Get("Event.KevinInvasion.Mogged"),
					GOLD,
					scale
				)
				if near(position, 90) then
					SoundController.Play(if king then "PumpGodSlam" else "EventWhoosh")
				end
			end
		end
	end)
	model.Destroying:Connect(function()
		removeEntry(model)
	end)
	entries[model] = entry
end

-- ------------------------------------------------------------------ chaque image

local function updateEntry(entry: Entry, now: number, serverNow: number)
	local body = entry.body
	local base = entry.base
	local scale = entry.scale
	local groundY = base.Position.Y - body.Size.Y / 2
	local busy = EventController.IsBusy()

	if entry.state == "Mogged" then
		-- Soufflé : il s'envole en tournoyant, puis s'efface
		local t = now - entry.stateAt
		local dir = entry.model:GetAttribute("FlyDir")
		local flyDir = if typeof(dir) == "Vector3" then dir else -base.LookVector
		local speed = if entry.king then 18 else 34
		local offset = flyDir * speed * t + Vector3.new(0, 26 * t - 9 * t * t, 0) * (if entry.king then 1.4 else 1)
		local spin = CFrame.fromAxisAngle(entry.spin, t * (if entry.king then 6 else 14))
		body.CFrame = (base + offset) * spin
		body.LocalTransparencyModifier = math.clamp((t - CFG.FlyTime * 0.55) / (CFG.FlyTime * 0.4), 0, 1)
		entry.ring.Transparency = 1
		entry.cue.Enabled = false
		for _, part in entry.crown do
			part.Transparency = 1
		end
		return
	end
	if entry.state == "Flee" then
		-- Il s'enfuit en courant vers l'extérieur, les bras en l'air, et disparaît
		local t = now - entry.stateAt
		local away = (base.Position - Events.Center) * Vector3.new(1, 0, 1)
		away = if away.Magnitude > 1e-3 then away.Unit else -base.LookVector
		local position = base.Position + away * 16 * t + Vector3.new(0, math.abs(math.sin(t * 14)) * 0.8, 0)
		body.CFrame = CFrame.lookAt(position, position + away)
		body.LocalTransparencyModifier = math.clamp((t - CFG.FleeTime * 0.5) / (CFG.FleeTime * 0.45), 0, 1)
		entry.ring.Transparency = 1
		entry.cue.Enabled = false
		local rig = entry.rig
		if rig then
			rig:Clear()
			rig:Turn("RightUpperArm", CFrame.Angles(0, 0, 2.6 + math.sin(t * 20) * 0.5))
			rig:Turn("LeftUpperArm", CFrame.Angles(0, 0, -2.6 - math.sin(t * 20 + 1) * 0.5))
			rig:Turn("Head", CFrame.Angles(0.4, 0, 0))
			rig:Apply()
		end
		return
	end

	-- Chute depuis le ciel à l'arrivée
	local spawnedAt = entry.model:GetAttribute("SpawnedAt")
	local drop = 0
	if not entry.landed and typeof(spawnedAt) == "number" then
		local u = (serverNow - spawnedAt) / DROP_TIME
		if u >= 1 then
			entry.landed = true
			if not busy and near(base.Position, 120) then
				puff(base.Position - Vector3.new(0, body.Size.Y / 2, 0), IDLE_RING, scale, 0)
				SoundController.Play("EventLand")
			end
		else
			drop = (1 - math.max(u, 0)) ^ 2 * DROP_HEIGHT
		end
	end

	local chargeW, poseW, poseStart = phaseOf(entry, serverNow)
	-- Début de pose : étincelles
	local posingNow = poseW > 0.5
	if posingNow and not entry.posing then
		entry.sparks:Emit(math.floor(14 * scale))
	end
	entry.posing = posingNow

	-- Le corps : accroupi pendant la préparation, petit saut au début de la pose ; il encaisse un mog (King)
	local kick = if poseStart then math.max(0, 1 - math.abs(serverNow - poseStart - 0.1) / 0.18) else 0
	local lean = CFrame.identity
	if entry.king then
		local hitAt = entry.model:GetAttribute("HitAt")
		local since = if typeof(hitAt) == "number" then serverNow - hitAt else math.huge
		local stagger = math.max(0, 1 - since / KING.Stagger)
		lean = CFrame.Angles(stagger * 0.35, 0, math.sin(since * 30) * 0.08 * stagger)
		if entry.flash then
			entry.flash.FillTransparency = 1 - stagger * 0.7
		end
	end
	local yaw = math.sin(now * 1.1 + entry.seed) * 0.12
	body.CFrame = base
		* CFrame.new(0, drop - chargeW * 0.35 * scale + kick * 0.6 * scale, 0)
		* CFrame.Angles(0, yaw + (if drop > 0 then drop * 0.3 else 0), 0)
		* lean

	-- Squelette : seulement près de la caméra (téléphone)
	if near(base.Position, ANIMATE_DISTANCE) then
		animateRig(entry, chargeW, poseW, serverNow)
	end

	-- Anneau au sol : blanc au repos, se remplit de jaune pendant la préparation, vert vif pendant la pose
	local ringSize = (4 + chargeW * 1 + poseW * 1.5) * scale
	local color = IDLE_RING:Lerp(CHARGE_RING, chargeW):Lerp(POSE_RING, poseW)
	entry.ring.Color = color
	entry.ring.Transparency = if drop > 0 then 1 else 0.8 - chargeW * 0.35 - poseW * 0.55
	entry.ring.Size = Vector3.new(0.12, ringSize, ringSize)
	entry.ring.CFrame = CFrame.new(base.Position.X, groundY + 0.08, base.Position.Z) * CFrame.Angles(0, 0, math.pi / 2)

	-- « NOW! » au-dessus du Kevin qui pose, quand on est à portée
	local inReach = flatDistance(entry) <= reachOf(entry)
	entry.cue.Enabled = active and not busy and posingNow and inReach
	if entry.cue.Enabled then
		entry.cueScale.Scale = 1 + math.max(math.sin(now * 14), 0) * 0.18
	end

	-- Couronne du King : sur sa tête, qui tourne doucement
	if #entry.crown > 0 then
		local top = body.CFrame * CFrame.new(0, body.Size.Y / 2 - 0.15 * scale, 0)
		local band = entry.crown[1]
		band.CFrame = top * CFrame.Angles(0, 0, math.pi / 2)
		for index = 2, #entry.crown do
			local spike = entry.crown[index]
			local angle = (spike:GetAttribute("Angle") :: number) + now * 0.8
			local radius = band.Size.Y * 0.42
			spike.CFrame = top * CFrame.new(math.cos(angle) * radius, band.Size.X * 0.7, math.sin(angle) * radius)
		end
	end
end

-- ------------------------------------------------------------------ bouton MOG

-- Ce que montre le bouton : prêt (un Kevin à portée pose), attendre, s'approcher, bloqué après un raté
local function buttonState(): (string, number)
	local now = workspace:GetServerTimeNow()
	local best, bestDistance = "Far", math.huge
	for _, entry in entries do
		if entry.state == "In" then
			local distance = flatDistance(entry)
			if distance <= reachOf(entry) then
				local _, poseW = phaseOf(entry, now)
				if poseW > 0.3 then
					return "Ready", distance
				end
				if distance < bestDistance then
					best, bestDistance = "Wait", distance
				end
			end
		end
	end
	return best, bestDistance
end

local function press()
	if not mogButton.Visible or os.clock() < cooldownUntil then
		return
	end
	popAt = os.clock()
	Remotes.KevinMog:FireServer()
end

-- Le Kevin le plus proche à portée (pour y afficher « TOO EARLY! »)
local function nearestEntry(): Entry?
	local best, bestDistance = nil, math.huge
	for _, entry in entries do
		local distance = flatDistance(entry)
		if entry.state == "In" and distance <= reachOf(entry) and distance < bestDistance then
			best, bestDistance = entry, distance
		end
	end
	return best
end

local function onResult(result)
	if typeof(result) ~= "table" then
		return
	end
	if result.ok then
		SoundController.Play(if result.king then "HitBoom" else "HitPunch")
		local entry = nil
		for _, candidate in entries do
			if candidate.model:GetAttribute("KevinId") == result.id then
				entry = candidate
			end
		end
		if entry and typeof(result.cash) == "number" then
			floatText(
				entry.base.Position + Vector3.new(0, entry.body.Size.Y / 2 + 2, 0),
				Texts.Get("Event.KevinInvasion.Cash", { cash = result.cash }),
				Color3.fromRGB(140, 255, 140),
				0.8
			)
			UIController.FlyToCounter("Cash", 3)
		end
	elseif result.reason == "Early" then
		SoundController.Play("RepMiss")
		cooldownLength = if typeof(result.cooldown) == "number" then result.cooldown else CFG.MissCooldown
		cooldownUntil = os.clock() + cooldownLength
		shakeUntil = os.clock() + 0.35
		local entry = nearestEntry()
		if entry then
			floatText(
				entry.base.Position + Vector3.new(0, entry.body.Size.Y / 2 + 1, 0),
				Texts.Get("Event.KevinInvasion.Early"),
				MISS_RED,
				0.8
			)
		end
	elseif result.reason == "Far" then
		shakeUntil = os.clock() + 0.25
	end
end

local function layout()
	local camera = workspace.CurrentCamera
	local size = camera and camera.ViewportSize or Vector2.new(800, 600)
	local phone = Ui.isPhonePortrait()
	-- Comme FLEX au Colisée : à gauche des boutons de saut et de course de Roblox
	local tall = not phone and size.X > size.Y and size.Y > 600
	mogButton.Position = if tall then UDim2.new(1, -182, 1, -56) else UDim2.new(1, -110, 1, -22)
	if phone then
		mogButton.Position = UDim2.new(1, -110, 1, -150)
	end
end

local function buildGui()
	gui = Ui.create("ScreenGui", { Name = "KevinMog", ResetOnSpawn = false, DisplayOrder = 3 })
	mogButton = Ui.button({
		Name = "Mog",
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(100, 100),
		BackgroundColor3 = Color3.fromRGB(120, 115, 130),
		TextColor3 = Color3.new(1, 1, 1),
		Text = Texts.Get("Event.KevinInvasion.Button"),
		TextStrokeTransparency = 0.2,
		Visible = false,
		Parent = gui,
	})
	Texts.OnReady(function()
		mogButton.Text = Texts.Get("Event.KevinInvasion.Button")
	end)
	local corner = mogButton:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(1, 0)
	end
	Ui.stroke(Color3.new(1, 1, 1), 3, 0.1).Parent = mogButton
	mogScale = Ui.create("UIScale", { Parent = mogButton })
	mogShade = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Parent = mogButton,
	}, { Ui.corner(UDim.new(1, 0)) })
	Ui.label({
		Name = "Key",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 4),
		Size = UDim2.fromOffset(22, 18),
		Text = Texts.Get("Event.KevinInvasion.Key"),
		TextColor3 = Color3.fromRGB(255, 240, 200),
		Visible = UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled,
		ZIndex = 3,
		Parent = mogButton,
	})
	hintLabel = Ui.label({
		-- Aligné à droite du bouton : centré, il passait sur le bouton COURIR du téléphone
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 0, -6),
		Size = UDim2.fromOffset(190, 24),
		Font = Enum.Font.GothamBold,
		Parent = mogButton,
	})
	mogButton.Activated:Connect(press)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and table.find(MOG_KEYS, input.KeyCode) then
			press()
		end
	end)
	Ui.watchViewport(layout)
	layout()
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function updateButton(now: number)
	-- Rangé aussi quand une fenêtre est ouverte (il la recouvrait sur téléphone)
	local show = active and not EventController.IsBusy() and not UIController.IsStatsHidden() and next(entries) ~= nil
	mogButton.Visible = show
	if not show then
		return
	end
	local state = buttonState()
	local cooling = now < cooldownUntil
	local color = if cooling
		then MISS_RED
		elseif state == "Ready" then POSE_RING
		elseif state == "Wait" then CHARGE_RING
		else Color3.fromRGB(120, 115, 130)
	mogButton.BackgroundColor3 = color
	mogButton.TextColor3 = if state == "Ready" or state == "Wait"
		then Color3.fromRGB(20, 30, 10)
		else Color3.new(1, 1, 1)
	mogShade.Size = UDim2.fromScale(1, if cooling then (cooldownUntil - now) / math.max(cooldownLength, 0.1) else 0)
	hintLabel.Text = if cooling
		then Texts.Get("Event.KevinInvasion.Early")
		elseif state == "Ready" then Texts.Get("Event.KevinInvasion.Now")
		elseif state == "Wait" then Texts.Get("Event.KevinInvasion.Hint")
		else Texts.Get("Event.KevinInvasion.Far")
	hintLabel.TextColor3 = if cooling then MISS_RED elseif state == "Ready" then POSE_RING else Color3.new(1, 1, 1)
	local pulse = if state == "Ready" and not cooling then 1 + math.max(math.sin(now * 16), 0) * 0.12 else 1
	local pop = math.max(0, 1 - (now - popAt) / 0.15) * 0.15
	mogScale.Scale = pulse - pop
	mogButton.Rotation = if now < shakeUntil then math.sin(now * 60) * 8 else 0
end

-- ------------------------------------------------------------------ messages du serveur

local function onEvent(message)
	if typeof(message) ~= "table" or message.kind ~= "KevinInvasion" then
		return
	end
	local state = message.state
	if state == "Started" then
		active = true
		cooldownUntil = 0
	elseif state == "Ended" then
		active = false
	end
	if EventController.IsBusy() then
		return
	end
	if state == "King" then
		UIController.Toast(Texts.Get("Event.KevinInvasion.King"))
		SoundController.Play("EventMega")
	elseif state == "KingDown" then
		if typeof(message.name) == "string" then
			UIController.Toast(Texts.Get("Event.KevinInvasion.KingDown", { name = message.name }))
		end
		SoundController.Play("EventCheer")
	elseif state == "Escaped" then
		UIController.Toast(Texts.Get("Event.KevinInvasion.Escaped"))
	elseif state == "Mogged" and message.userId ~= player.UserId and typeof(message.position) == "Vector3" then
		if near(message.position, 60) then
			SoundController.Play("HitPunch", 1.2)
		end
	end
end

function KevinInvasionController.Init(controllers)
	EventController = controllers.EventController
	SoundController = controllers.SoundController
	UIController = controllers.UIController
end

function KevinInvasionController.Start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "KevinFx"
	fxFolder.Parent = workspace
	buildGui()
	for _, model in CollectionService:GetTagged("EventKevin") do
		addKevin(model)
	end
	CollectionService:GetInstanceAddedSignal("EventKevin"):Connect(function(model)
		task.defer(addKevin, model) -- ses attributs et ses pièces arrivent avec lui
	end)
	CollectionService:GetInstanceRemovedSignal("EventKevin"):Connect(function(model)
		if model:IsA("Model") then
			removeEntry(model)
		end
	end)
	-- Un joueur qui arrive pendant l'invasion : les Kevins sont déjà là
	active = #CollectionService:GetTagged("EventKevin") > 0
	Remotes.CityEvent.OnClientEvent:Connect(onEvent)
	Remotes.KevinMog.OnClientEvent:Connect(onResult)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if next(entries) then
			local serverNow = workspace:GetServerTimeNow()
			for _, entry in entries do
				if entry.body.Parent then
					updateEntry(entry, now, serverNow)
				end
			end
		end
		updateButton(now)
	end)
end

return KevinInvasionController
