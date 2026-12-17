-- Aura d'Ascension (D139, Config/Ascension.luau Aura) : chaque joueur qui a franchi un cran d'Ascension (attribut
-- Ascension du joueur, posé par StatsService) porte une aura visible par tous, de plus en plus folle :
-- - cran 1+ : anneau en segments qui tourne à ses pieds, lueur au sol, étincelles qui montent, lumière ;
-- - OrbsFrom+ : orbes qui tournent autour de lui (une de plus par cran) ;
-- - HaloFrom+ : auréole au-dessus de la tête ;
-- - SparksFrom+ : petits éclairs, la lumière crépite ;
-- - dernier cran : toutes les couleurs tournent (arc-en-ciel).
-- Purement visuel : rien n'est envoyé au serveur. Dessinée seulement près de la caméra (téléphones), et les pièces sont
-- déplacées en un seul appel par image (BulkMoveTo).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ascension = require(ReplicatedStorage.Shared.Config.Ascension)
local Look = require(ReplicatedStorage.Shared.Look)
local Ui = require(script.Parent.Parent.Ui)

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SPARK = "rbxasset://textures/particles/fire_sparks_main.dds"
local SEGMENTS = 14
local HALO_SEGMENTS = 10
local CHECK_INTERVAL = 0.5
local FADE = 0.6 -- secondes d'apparition

type Aura = {
	level: number,
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	head: BasePart?,
	model: Model,
	segments: { BasePart },
	orbs: { BasePart },
	halo: { BasePart },
	disc: BasePart,
	light: PointLight,
	emitters: { ParticleEmitter },
	targets: { [BasePart]: number }, -- transparence de chaque pièce une fois apparue
	radius: number,
	started: number,
	phase: number, -- décalage de rotation (deux auras voisines ne tournent pas pareil)
}

local AscensionController = {}

local auras: { [Player]: Aura } = {}

local function quietPart(props: { [string]: any }): Part
	local part = Ui.create("Part", props)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	return part
end

-- Particules qui montent du disque couché (sa face « Right » regarde le ciel)
local function emitter(props: { [string]: any }): ParticleEmitter
	local base = {
		LightInfluence = 0,
		LightEmission = 1,
		EmissionDirection = Enum.NormalId.Right,
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		ShapePartial = 0.7, -- près du bord : un anneau d'étincelles, pas un disque plein
	}
	for key, value in props do
		base[key] = value
	end
	return Ui.create("ParticleEmitter", base)
end

local function remove(who: Player)
	local aura = auras[who]
	if aura then
		auras[who] = nil
		aura.model:Destroy()
	end
end

local function build(who: Player, character: Model, level: number): Aura?
	local spec = Ascension.Levels[level]
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not spec or not root or not humanoid then
		return nil
	end
	local cfg = Ascension.Aura
	local radius = cfg.RingRadius * (1 + cfg.RingGrow * (level - 1))
	local level01 = (level - 1) / math.max(#Ascension.Levels - 1, 1)
	local model = Instance.new("Model")
	model.Name = "AscensionAura"
	model:SetAttribute("ActivityProps", true) -- Ground l'ignore (ce n'est pas du sol)
	local targets = {}

	-- Anneau en segments, un sur deux plus clair
	local segments = {}
	local length = 2 * math.pi * radius / SEGMENTS * 0.7
	for index = 1, SEGMENTS do
		local part = quietPart({
			Name = "Segment",
			Size = Vector3.new(0.3 + level01 * 0.15, 0.08, length),
			Color = if index % 2 == 0 then spec.Glow else spec.Color,
			Transparency = 1,
			Parent = model,
		})
		targets[part] = 0.2
		table.insert(segments, part)
	end
	-- Lueur au sol, source des étincelles et de la lumière
	local disc = quietPart({
		Name = "Glow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, radius * 2, radius * 2),
		Color = spec.Color,
		Transparency = 1,
		Parent = model,
	})
	targets[disc] = 0.82
	local emitters = {
		emitter({
			Name = "Sparkles",
			Texture = SPARKLE,
			Color = ColorSequence.new(spec.Glow, spec.Color),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.45 + level01 * 0.45),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Transparency = NumberSequence.new(0.1, 1),
			Lifetime = NumberRange.new(cfg.Sparks.Lifetime * 0.7, cfg.Sparks.Lifetime),
			Rate = cfg.Sparks.Rate + cfg.Sparks.RatePerLevel * (level - 1),
			Speed = NumberRange.new(cfg.Sparks.Speed * 0.6, cfg.Sparks.Speed * (1 + level01)),
			SpreadAngle = Vector2.new(15, 15),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-120, 120),
			Parent = disc,
		}),
	}
	if level >= cfg.SparksFrom then
		table.insert(
			emitters,
			emitter({
				Name = "Bolts",
				Texture = SPARK,
				Color = ColorSequence.new(Color3.new(1, 1, 1), spec.Glow),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1.4),
					NumberSequenceKeypoint.new(1, 0),
				}),
				Transparency = NumberSequence.new(0, 1),
				Lifetime = NumberRange.new(0.25, 0.4),
				Rate = 8,
				Speed = NumberRange.new(9, 15),
				SpreadAngle = Vector2.new(30, 30),
				Parent = disc,
			})
		)
	end
	local light = Ui.create("PointLight", {
		Color = spec.Color,
		Brightness = 0,
		Range = cfg.Light.Range * (1 + level01 * 0.6),
		Shadows = false,
		Parent = disc,
	})

	-- Orbes qui tournent autour du corps
	local orbs = {}
	if level >= cfg.OrbsFrom then
		for index = 1, level - cfg.OrbsFrom + 2 do
			local orb = quietPart({
				Name = "Orb",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * cfg.OrbSize,
				Color = if index % 2 == 0 then spec.Color else spec.Glow,
				Transparency = 1,
				Parent = model,
			})
			targets[orb] = 0.05
			table.insert(orbs, orb)
		end
	end
	-- Auréole au-dessus de la tête
	local halo = {}
	if level >= cfg.HaloFrom then
		for _ = 1, HALO_SEGMENTS do
			local part = quietPart({
				Name = "Halo",
				Size = Vector3.new(0.14, 0.1, 0.5),
				Color = spec.Glow,
				Transparency = 1,
				Parent = model,
			})
			targets[part] = 0.1
			table.insert(halo, part)
		end
	end
	model.Parent = workspace
	return {
		level = level,
		character = character,
		root = root,
		humanoid = humanoid,
		head = character:FindFirstChild("Head") :: BasePart?,
		model = model,
		segments = segments,
		orbs = orbs,
		halo = halo,
		disc = disc,
		light = light,
		emitters = emitters,
		targets = targets,
		radius = radius,
		started = os.clock(),
		phase = (who.UserId % 97) / 97 * 2 * math.pi,
	}
end

-- Qui doit porter une aura (cran > 0, personnage présent, près de la caméra) : créer, refaire ou retirer
local function refresh()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	local maxDistance = Ascension.Aura.MaxDistance
	for _, who in Players:GetPlayers() do
		local level = who:GetAttribute("Ascension")
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local wanted = typeof(level) == "number"
			and level > 0
			and root ~= nil
			and (eye == nil or (root.Position - eye).Magnitude <= maxDistance)
		local aura = auras[who]
		if not wanted then
			remove(who)
		elseif not aura or aura.level ~= level or aura.character ~= character or not aura.root.Parent then
			remove(who)
			local built = build(who, character :: Model, math.min(level :: number, #Ascension.Levels))
			if built then
				auras[who] = built
			end
		end
	end
end

local parts: { BasePart } = {}
local frames: { CFrame } = {}

local function step()
	local t = os.clock()
	local cfg = Ascension.Aura
	table.clear(parts)
	table.clear(frames)
	for who, aura in auras do
		local root = aura.root
		if not root.Parent then
			remove(who)
			continue
		end
		local shown = math.clamp((t - aura.started) / FADE, 0, 1)
		for part, target in aura.targets do
			part.Transparency = 1 - (1 - target) * shown
		end
		local crackle = if aura.level >= cfg.SparksFrom
			then 0.75 + 0.5 * math.abs(math.sin(t * 23) * math.sin(t * 7.3))
			else 1 + 0.15 * math.sin(t * 3)
		aura.light.Brightness = cfg.Light.Brightness * (1 + aura.level * 0.08) * shown * crackle

		-- Pieds : sous le centre du corps, à la hauteur des hanches
		local position = root.Position
		local feet = position - Vector3.new(0, aura.humanoid.HipHeight + root.Size.Y / 2 - 0.08, 0)
		table.insert(parts, aura.disc)
		table.insert(frames, CFrame.new(feet) * CFrame.Angles(0, 0, math.pi / 2))
		local spin = aura.phase + t * cfg.RingSpin * 2 * math.pi
		local breathe = aura.radius * (1 + math.sin(t * 2.2 + aura.phase) * 0.04)
		local count = #aura.segments
		for index, segment in aura.segments do
			local angle = spin + (index - 1) / count * 2 * math.pi
			local at = feet + Vector3.new(math.cos(angle) * breathe, 0, math.sin(angle) * breathe)
			table.insert(parts, segment)
			table.insert(frames, CFrame.lookAt(at, feet) * CFrame.Angles(0, math.pi / 2, 0))
		end

		-- Orbes : chacun sur son orbite, qui monte et descend le long du corps
		local orbCount = #aura.orbs
		local height = position.Y - feet.Y
		for index, orb in aura.orbs do
			local k = (index - 1) / math.max(orbCount, 1)
			local angle = aura.phase - t * cfg.OrbSpin * 2 * math.pi + k * 2 * math.pi
			local y = feet.Y + height * (1 + 0.55 * math.sin(t * 1.7 + k * 5.3))
			local r = cfg.OrbRadius * (1 + 0.08 * math.sin(t * 2.6 + k * 3))
			table.insert(parts, orb)
			table.insert(frames, CFrame.new(position.X + math.cos(angle) * r, y, position.Z + math.sin(angle) * r))
		end

		-- Auréole : un petit anneau qui tourne au-dessus de la tête
		local head = aura.head
		if #aura.halo > 0 and head and head.Parent then
			local top = head.Position
				+ Look.HeadOffset(aura.character)
				+ Vector3.new(0, head.Size.Y * 0.95 + 0.3 + math.sin(t * 2) * 0.08, 0)
			local haloRadius = math.max(head.Size.X * 0.55, 0.7)
			for index, part in aura.halo do
				local angle = -spin * 0.7 + (index - 1) / #aura.halo * 2 * math.pi
				local at = top + Vector3.new(math.cos(angle) * haloRadius, 0, math.sin(angle) * haloRadius)
				table.insert(parts, part)
				table.insert(frames, CFrame.lookAt(at, top) * CFrame.Angles(0, math.pi / 2, 0))
			end
		end

		-- Dernier cran : les couleurs tournent
		if aura.level >= #Ascension.Levels then
			local hue = (t * cfg.RainbowSpeed + aura.phase) % 1
			for index, segment in aura.segments do
				segment.Color = Color3.fromHSV((hue + index / count) % 1, 0.75, 1)
			end
			for index, orb in aura.orbs do
				orb.Color = Color3.fromHSV((hue + index / math.max(orbCount, 1)) % 1, 0.6, 1)
			end
			aura.disc.Color = Color3.fromHSV(hue, 0.7, 1)
			aura.light.Color = aura.disc.Color
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function AscensionController.Start()
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(remove)
	task.spawn(function()
		while true do
			refresh()
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return AscensionController
