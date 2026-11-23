-- Effets du village de saison (D140), tout en local et seulement pendant la saison (SeasonController) :
-- - Neige (tag "SeasonSnow" = la zone) : un nuage de flocons qui suit la caméra quand elle est dans la zone, au lieu
--   d'un émetteur géant sur tout le village (beaucoup plus dense pour bien moins de particules, téléphones).
-- - Aura du grand sapin (tag "SeasonTreeFx", attributs Height et Radius) : étincelles dorées qui montent, traînées
--   lumineuses en spirale jusqu'à l'étoile, anneau doré qui pulse au sol, lumière chaude.
-- - Étoiles (tag "SeasonStar", attribut Size) : scintillement, poussière d'étoile, lumière qui pulse.
-- - Fumée de cheminée (tag "SeasonChimney").
-- Chaque effet s'éteint loin de la caméra (Seasons.Fx.Distance). Réglages : Seasons.Fx.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Seasons = require(ReplicatedStorage.Shared.Config.Seasons)

local FX = Seasons.Fx
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SOFT = "rbxasset://textures/particles/smoke_main.dds"

type Effect = {
	anchor: BasePart,
	parts: { Instance }, -- tout ce que l'effet a créé (détruit avec lui)
	toggles: { Instance }, -- émetteurs, lumières, traînées allumés ou éteints ensemble
	inside: ((eye: Vector3) -> boolean)?, -- par défaut : à moins de FX.Distance de l'objet
	update: ((t: number) -> ())?,
	active: boolean,
}

local SeasonFx = {}

local effects: { [Instance]: Effect } = {}
local folder: Folder? = nil
local open = false

local function container(): Folder
	if not folder or not folder.Parent then
		local created = Instance.new("Folder")
		created.Name = "SeasonFx"
		created.Parent = workspace
		folder = created
	end
	return folder :: Folder
end

local function curve(points: { { number } }): NumberSequence
	local keys = {}
	for _, point in points do
		table.insert(keys, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keys)
end

local function localPart(effect: Effect, name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = container()
	table.insert(effect.parts, part)
	return part
end

local function make(effect: Effect, className: string, parent: Instance, props: { [string]: any }): any
	local object = Instance.new(className) :: any
	for key, value in props do
		object[key] = value
	end
	object.Enabled = false
	object.Parent = parent
	table.insert(effect.toggles, object)
	return object
end

local function newEffect(anchor: BasePart): Effect
	return { anchor = anchor, parts = {}, toggles = {}, active = false }
end

local function wave(t: number, period: number, range: NumberRange): number
	local k = (math.sin(t * 2 * math.pi / period) + 1) / 2
	return range.Min + (range.Max - range.Min) * k
end

-- Hauteur du sol sous un point (pièces de décor comprises), pour poser l'anneau du sapin
local function groundBelow(position: Vector3, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
	return if hit then hit.Position.Y else position.Y
end

-- ------------------------------------------------------------------ neige
local function makeSnow(zone: BasePart): Effect
	local cfg = FX.Snow
	local effect = newEffect(zone)
	local cloud = localPart(effect, "SnowCloud", Vector3.new(cfg.Area, 1, cfg.Area), zone.CFrame)
	local function flakes(name: string, spec)
		make(effect, "ParticleEmitter", cloud, {
			Name = name,
			Texture = SOFT,
			Rate = spec.Rate,
			Lifetime = spec.Lifetime,
			Speed = spec.Speed,
			Size = curve({ { 0, spec.Size }, { 1, spec.Size } }),
			Transparency = curve({ { 0, 1 }, { 0.08, 0.1 }, { 0.9, 0.1 }, { 1, 1 } }),
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)),
			LightEmission = 0.25,
			LightInfluence = 0.6,
			EmissionDirection = Enum.NormalId.Bottom,
			SpreadAngle = Vector2.new(10, 10),
			Acceleration = cfg.Wind,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-40, 40),
		})
	end
	flakes("BigFlakes", cfg.Big)
	flakes("SmallFlakes", cfg.Small)
	effect.inside = function(eye)
		local offset = zone.CFrame:PointToObjectSpace(eye)
		return math.abs(offset.X) <= zone.Size.X / 2 and math.abs(offset.Z) <= zone.Size.Z / 2
	end
	effect.update = function()
		local camera = workspace.CurrentCamera
		if camera then
			local eye = camera.CFrame.Position
			-- Le nuage suit la caméra, un peu en avant pour que la neige tombe devant elle
			local ahead = camera.CFrame.LookVector * Vector3.new(1, 0, 1) * (cfg.Area * 0.2)
			cloud.CFrame = CFrame.new(eye + ahead + Vector3.new(0, cfg.Above, 0))
		end
	end
	return effect
end

-- ------------------------------------------------------------------ aura du sapin
local function makeTree(anchor: BasePart): Effect
	local cfg = FX.Tree
	local effect = newEffect(anchor)
	local height = anchor:GetAttribute("Height")
	local radius = anchor:GetAttribute("Radius")
	local h: number = if typeof(height) == "number" then height else 30
	local r: number = if typeof(radius) == "number" then radius else 10
	local base = anchor.Position

	-- Étincelles dorées qui montent tout autour
	local volume =
		localPart(effect, "TreeAura", Vector3.new(r * 2.2, h, r * 2.2), CFrame.new(base + Vector3.new(0, h / 2, 0)))
	make(effect, "ParticleEmitter", volume, {
		Name = "Sparks",
		Texture = SPARKLE,
		Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = cfg.SparkRate,
		Lifetime = cfg.SparkLifetime,
		Speed = NumberRange.new(0.4, 1.4),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, cfg.Rise, 0),
		Size = curve({ { 0, 0 }, { 0.25, cfg.SparkSize }, { 1, 0 } }),
		Transparency = curve({ { 0, 0.2 }, { 1, 1 } }),
		Color = ColorSequence.new(cfg.Gold, cfg.White),
		LightEmission = 1,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
	})

	-- Lumière chaude au cœur du sapin
	local core = localPart(effect, "TreeLight", Vector3.one, CFrame.new(base + Vector3.new(0, h * 0.4, 0)))
	local light = make(effect, "PointLight", core, {
		Color = cfg.Gold,
		Range = cfg.LightRange,
		Brightness = cfg.LightBrightness.Min,
		Shadows = false,
	})

	-- Anneau doré qui pulse au sol
	local groundY = groundBelow(base + Vector3.new(r * 1.15, 0, 0), { anchor, container() })
	local ring = localPart(
		effect,
		"TreeRing",
		Vector3.new(0.15, r * 2.6, r * 2.6),
		CFrame.new(base.X, groundY + 0.08, base.Z) * CFrame.Angles(0, 0, math.pi / 2)
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = cfg.Gold

	-- Traînées lumineuses en spirale : une petite tête brillante qui monte en tournant jusqu'à l'étoile
	local ribbons = {}
	for i = 1, cfg.Ribbons do
		local head = localPart(effect, `Ribbon{i}`, Vector3.one * 0.4, CFrame.new(base))
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, 0.45, 0)
		top.Parent = head
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -0.45, 0)
		bottom.Parent = head
		local trail = make(effect, "Trail", head, {
			Attachment0 = top,
			Attachment1 = bottom,
			Lifetime = 1.4,
			LightEmission = 1,
			FaceCamera = true,
			Color = ColorSequence.new(cfg.White, cfg.Gold),
			Transparency = curve({ { 0, 0 }, { 1, 1 } }),
			WidthScale = curve({ { 0, 1 }, { 1, 0 } }),
		})
		make(effect, "ParticleEmitter", head, {
			Name = "Glint",
			Texture = SPARKLE,
			Rate = 14,
			Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(0, 0.5),
			Size = curve({ { 0, 0.9 }, { 1, 0 } }),
			Color = ColorSequence.new(cfg.White),
			LightEmission = 1,
		})
		table.insert(ribbons, { head = head, trail = trail, phase = (i - 1) / cfg.Ribbons, last = 0 })
	end

	effect.update = function(t)
		light.Brightness = wave(t, cfg.RingPulse * 2, cfg.LightBrightness)
		ring.Transparency = wave(t, cfg.RingPulse, NumberRange.new(0.55, 0.88))
		for _, ribbon in ribbons do
			local progress = (t * cfg.RibbonClimb + ribbon.phase) % 1
			if progress < ribbon.last then
				-- Retour en bas : pas de trait du sommet au sol
				ribbon.trail:Clear()
			end
			ribbon.last = progress
			local angle = (t * cfg.RibbonTurns + ribbon.phase) * 2 * math.pi
			local reach = r * (1.05 - progress * 0.9) + 1
			ribbon.head.CFrame =
				CFrame.new(base + Vector3.new(math.cos(angle) * reach, progress * h, math.sin(angle) * reach))
		end
	end
	return effect
end

-- ------------------------------------------------------------------ étoiles
local function makeStar(anchor: BasePart): Effect
	local cfg = FX.Star
	local effect = newEffect(anchor)
	local attribute = anchor:GetAttribute("Size")
	local size: number = if typeof(attribute) == "number" then attribute else 2
	local holder = localPart(effect, "StarFx", Vector3.one, anchor.CFrame)
	make(effect, "ParticleEmitter", holder, {
		Name = "Twinkle",
		Texture = SPARKLE,
		Rate = cfg.TwinkleRate,
		Lifetime = NumberRange.new(0.6, 1),
		Speed = NumberRange.new(0, 0),
		LockedToPart = true,
		Size = curve({ { 0, 0 }, { 0.4, size * 2.2 }, { 1, 0 } }),
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 240), cfg.Color),
		LightEmission = 1,
		ZOffset = 2,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
	})
	make(effect, "ParticleEmitter", holder, {
		Name = "Dust",
		Texture = SPARKLE,
		Rate = cfg.DustRate,
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(size * 0.8, size * 1.6),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 2,
		Acceleration = Vector3.new(0, -0.6, 0),
		Size = curve({ { 0, size * 0.3 }, { 1, 0 } }),
		Color = ColorSequence.new(cfg.Color),
		LightEmission = 1,
	})
	local light = make(effect, "PointLight", holder, {
		Color = cfg.Color,
		Range = size * cfg.LightRange,
		Brightness = cfg.LightBrightness.Min,
		Shadows = false,
	})
	local offset = math.random() * cfg.Pulse
	effect.update = function(t)
		light.Brightness = wave(t + offset, cfg.Pulse, cfg.LightBrightness)
	end
	return effect
end

-- ------------------------------------------------------------------ cheminée
local function makeChimney(anchor: BasePart): Effect
	local cfg = FX.Smoke
	local effect = newEffect(anchor)
	local holder = localPart(effect, "ChimneySmoke", Vector3.one, anchor.CFrame)
	make(effect, "ParticleEmitter", holder, {
		Name = "Smoke",
		Texture = SOFT,
		Rate = cfg.Rate,
		Lifetime = cfg.Lifetime,
		Speed = NumberRange.new(2.5, 3.5),
		SpreadAngle = Vector2.new(8, 8),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = FX.Snow.Wind + Vector3.new(0, 0.3, 0),
		Size = curve({ { 0, cfg.Size.Min }, { 1, cfg.Size.Max } }),
		Transparency = curve({ { 0, 0.45 }, { 1, 1 } }),
		Color = ColorSequence.new(cfg.Color),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-15, 15),
	})
	return effect
end

-- ------------------------------------------------------------------ cycle de vie
local MAKERS: { [string]: (BasePart) -> Effect } = {
	SeasonSnow = makeSnow,
	SeasonTreeFx = makeTree,
	SeasonStar = makeStar,
	SeasonChimney = makeChimney,
}

local function remove(anchor: Instance)
	local effect = effects[anchor]
	if effect then
		effects[anchor] = nil
		for _, part in effect.parts do
			part:Destroy()
		end
	end
end

local function add(anchor: Instance, maker: (BasePart) -> Effect)
	if anchor:IsA("BasePart") and not effects[anchor] then
		effects[anchor] = maker(anchor)
	end
end

-- Allume les effets proches de la caméra (pendant la saison), éteint les autres
function SeasonFx.Refresh(isOpen: boolean)
	open = isOpen
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for anchor, effect in effects do
		if not anchor.Parent then
			remove(anchor)
			continue
		end
		local near = if effect.inside
			then effect.inside(eye)
			else (effect.anchor.Position - eye).Magnitude <= FX.Distance
		local active = open and near
		if active ~= effect.active then
			effect.active = active
			for _, toggle in effect.toggles do
				(toggle :: any).Enabled = active
			end
		end
	end
end

function SeasonFx.Start()
	for tag, maker in MAKERS do
		for _, anchor in CollectionService:GetTagged(tag) do
			add(anchor, maker)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(anchor)
			add(anchor, maker)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	end
	RunService.Heartbeat:Connect(function()
		if not open then
			return
		end
		local t = os.clock()
		for _, effect in effects do
			if effect.active and effect.update then
				effect.update(t)
			end
		end
	end)
end

return SeasonFx
