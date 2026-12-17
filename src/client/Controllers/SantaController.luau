-- Combat de Swole Santa à la patinoire (D140, SantaService) : dessine tout ce que le serveur décide, à son heure
-- (workspace:GetServerTimeNow), pour le combattant et les spectateurs : Santa qui saute, charge en traîneau, lance
-- et s'étourdit (son squelette, BossRig) ; les zones d'attaque au sol (PumpGod/Zones : jamais d'attaque sans zone) ;
-- cadeaux, boule de neige, sucre d'orge, tempête ; cloches dorées à toucher ; barres de vie du combattant.
-- Pendant la finale, c'est l'activité BossFights/SleighLift qui tient Santa (debout dans le traîneau soulevé).
-- Sons (Config/Sounds.luau, Santa*) pour le combattant et les spectateurs proches, musique de boss pendant le combat
-- (SoundController.SetArena). Glace glissante (Santa.Ice) : le combattant prend de l'élan et glisse avant de
-- s'arrêter ; seulement chez lui (le serveur ne compte que sa position pour les coups, ça ne l'avantage pas).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Santa = require(ReplicatedStorage.Shared.Config.Santa)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(script.Parent.Parent.Ui)
local Zones = require(script.Parent.Parent.PumpGod.Zones)
local Fx = require(script.Parent.Parent.PumpGod.Fx)
local BossRig = require(script.Parent.Parent.BossFights.BossRig)
local SantaProps = require(script.Parent.Parent.SantaProps)
local ImpactFx = require(script.Parent.Parent.ImpactFx)

local localPlayer = Players.LocalPlayer
local SoundController

local GOLD = Color3.fromRGB(255, 205, 70)
local RED = Color3.fromRGB(235, 60, 60)
local GREEN = Color3.fromRGB(90, 220, 110)
local SNOW = Color3.fromRGB(235, 245, 255)
local FEEL = Santa.Feel

type Move = { from: Vector3, to: Vector3, start: number, arrive: number, style: string }

type Fight = {
	player: Player,
	model: Model,
	body: BasePart,
	pivotFromBody: CFrame,
	rig: any?,
	center: Vector3,
	edge: number,
	move: Move,
	dizzyUntil: number,
	hitAt: number,
	roarAt: number, -- il enrage (début des manches 2 et 3)
	hp: number, -- vie du combattant (battement rouge quand elle est basse)
	beatAt: number,
	pose: { kind: string, start: number, impact: number }?,
	finale: boolean,
	ended: boolean,
	won: boolean?,
	endedAt: number,
	things: { any }, -- tout ce qu'il faut détruire à la fin (zones, objets)
	bells: { [number]: { model: Model, zone: any, at: Vector3, born: number, beam: BasePart } },
	sleigh: Model?,
}

local fight: Fight? = nil
local gui: ScreenGui
local hud: Frame
local hpFill: Frame
local bossFill: Frame
local roundLabel: TextLabel
local banner: TextLabel
local goalLabel: TextLabel -- consigne permanente : toucher les cloches (D148)
local bellArrow: TextLabel -- flèche au bord de l'écran vers la cloche la plus proche, hors champ (D148)

local SantaController = {}
local pointToBell: (Fight, number) -> ()

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function mine(f: Fight?): boolean
	return f ~= nil and f.player == localPlayer
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Le joueur voit-il la patinoire de près (spectateur) ?
local function near(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < Santa.HearRange
end

-- Effet sonore du combat, pour le combattant et les spectateurs proches
local function sfx(f: Fight?, name: string, pitch: number?)
	if SoundController and f and (mine(f) or near(f.center)) then
		SoundController.Play(name, pitch)
	end
end

local function sfxAt(f: Fight, time: number, name: string, pitch: number?)
	task.delay(math.max(time - serverNow(), 0), function()
		if fight == f then
			sfx(f, name, pitch)
		end
	end)
end

local function keep(f: Fight, thing: any)
	table.insert(f.things, thing)
	return thing
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Secousse de caméra si le joueur (combattant ou spectateur) est près de l'impact ; plus forte au plus près
local function shakeNear(at: Vector3, cfg: { Distance: number, Strength: number }, duration: number?)
	local root = rootOf(localPlayer)
	if not root then
		return
	end
	local d = (root.Position - at).Magnitude
	if d < cfg.Distance then
		ImpactFx.Shake(cfg.Strength * (1 - 0.6 * d / cfg.Distance), duration or FEEL.ShakeTime)
	end
end

-- ------------------------------------------------------------------ interface (combattant seulement)
local function showBanner(text: string, time: number, color: Color3?)
	banner.Text = text
	banner.TextColor3 = color or GOLD
	banner.Visible = true
	banner.Size = UDim2.fromScale(0.9, 0.16)
	TweenService:Create(banner, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(0.8, 0.12),
	}):Play()
	local text0 = text
	task.delay(time, function()
		if banner.Text == text0 then
			banner.Visible = false
		end
	end)
end

local function setBar(fill: Frame, value: number, max: number)
	TweenService
		:Create(fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(math.clamp(value / math.max(max, 1), 0, 1), 1) })
		:Play()
end

local function bar(parent: Instance, order: number, labelKey: string, color: Color3): Frame
	local row = Ui.create("Frame", {
		Size = UDim2.new(1, 0, 0.5, -4),
		Position = UDim2.new(0, 0, (order - 1) * 0.5, (order - 1) * 4),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Ui.label({
		Size = UDim2.fromScale(0.3, 1),
		Text = Texts.Get(labelKey),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
	local back = Ui.create("Frame", {
		Position = UDim2.fromScale(0.33, 0.15),
		Size = UDim2.fromScale(0.67, 0.7),
		BackgroundColor3 = Color3.fromRGB(25, 25, 35),
		Parent = row,
	}, { Ui.corner(UDim.new(0.5, 0)), Ui.stroke(Color3.new(1, 1, 1), 2, 0.3) })
	return Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		Parent = back,
	}, { Ui.corner(UDim.new(0.5, 0)) })
end

local function buildGui()
	gui = Ui.create("ScreenGui", {
		Name = "SantaFight",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		IgnoreGuiInset = true,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	hud = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.1),
		Size = UDim2.fromScale(0.5, 0.09),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}, { Ui.create("UISizeConstraint", { MaxSize = Vector2.new(460, 90) }) })
	hpFill = bar(hud, 1, "Santa.You", GREEN)
	bossFill = bar(hud, 2, "Boss.Santa", RED)
	roundLabel = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -2),
		Size = UDim2.fromScale(0.6, 0.45),
		Text = "",
		TextColor3 = GOLD,
		Parent = hud,
	})
	goalLabel = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.2),
		Size = UDim2.fromScale(0.62, 0.05),
		Text = Texts.Get("Santa.Goal"),
		TextColor3 = GOLD,
		Visible = false,
		Parent = gui,
	}, { Ui.create("UISizeConstraint", { MaxSize = Vector2.new(620, 44) }) })
	bellArrow = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(64, 64),
		Text = "▶",
		TextColor3 = GOLD,
		Visible = false,
		Parent = gui,
	})
	banner = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.34),
		Size = UDim2.fromScale(0.8, 0.12),
		Text = "",
		TextColor3 = GOLD,
		Visible = false,
		Parent = gui,
	}, { Ui.create("UISizeConstraint", { MaxSize = Vector2.new(900, 120) }) })
end

-- ------------------------------------------------------------------ Santa : position, pose
local function bossFeet(f: Fight, t: number): (Vector3, number)
	local move = f.move
	if t >= move.arrive or move.arrive <= move.start then
		return move.to, 0
	elseif t <= move.start then
		return move.from, 0
	end
	local k = (t - move.start) / (move.arrive - move.start)
	if move.style == "Charge" then
		return move.from:Lerp(move.to, k), 0
	end
	-- Saut : un arc, l'arrivée en douceur
	return move.from:Lerp(move.to, smooth(k)), math.sin(math.pi * k) * Santa.Hop.Height
end

local function renderBoss(f: Fight, now: number)
	if f.finale or not f.model.Parent then
		return
	end
	local t = serverNow()
	local feet, lift = bossFeet(f, t)
	local move = f.move
	local charging = move.style == "Charge" and t > move.start and t < move.arrive
	-- Il regarde le combattant ; en charge, droit devant lui
	local target = feet + Vector3.new(0, 0, -1)
	if charging then
		target = feet + (move.to - move.from) * Vector3.new(1, 0, 1)
	else
		local root = rootOf(f.player)
		if root then
			target = root.Position
		end
	end
	local dizzy = t < f.dizzyUntil
	local spin = if dizzy then CFrame.Angles(0, math.sin(now * 6) * 0.5, math.sin(now * 9) * 0.12) else CFrame.identity
	local lean = if charging then CFrame.Angles(-math.rad(18), 0, 0) else CFrame.identity
	local recoil = math.max(1 - (now - f.hitAt) / 0.35, 0)
	local knock = CFrame.Angles(math.rad(14) * recoil, 0, 0)
	local roar = math.max(1 - (now - f.roarAt) / FEEL.Enrage.Time, 0)
	if roar > 0 then
		knock *= CFrame.Angles(-0.2 * math.sin(math.pi * roar), math.sin(now * 40) * 0.04 * roar, 0)
	end
	local fall = CFrame.identity
	if f.ended and f.won then
		fall = CFrame.Angles(math.rad(80) * smooth((now - f.endedAt) / 0.9), 0, 0)
	end
	local half = f.body.Size.Y / 2
	local at = feet + Vector3.new(0, half + lift, 0)
	local flatTarget = Vector3.new(target.X, at.Y, target.Z)
	if (flatTarget - at).Magnitude < 0.1 then
		flatTarget = at + Vector3.new(0, 0, -1)
	end
	local bodyCF = CFrame.lookAt(at, flatTarget) * spin * lean * knock * fall
	f.model:PivotTo(bodyCF * f.pivotFromBody)

	local rig = f.rig
	if not rig then
		return
	end
	rig:Clear()
	local up = bodyCF.UpVector
	local side = rig:Side()
	local forward = bodyCF.LookVector
	local shoulderL, shoulderR = rig:Joint("LeftUpperArm"), rig:Joint("RightUpperArm")
	local pose = f.pose
	local windup = if pose then smooth((t - pose.start) / math.max(pose.impact - pose.start, 0.1)) else 0
	local throwing = pose ~= nil and t < pose.impact + 0.35
	if f.ended and not f.won then
		-- Il gagne : double biceps
		for _, s in { "Left", "Right" } do
			local sx = if s == "Right" then 1 else -1
			local shoulder = if s == "Right" then shoulderR else shoulderL
			rig:Reach(s, shoulder + side * sx * 2.4 + up * 2.2, -up)
		end
	elseif roar > 0 then
		-- Il enrage : double biceps tremblant, tête en arrière
		for _, s in { "Left", "Right" } do
			local sx = if s == "Right" then 1 else -1
			local shoulder = if s == "Right" then shoulderR else shoulderL
			local tremble = up * math.sin(now * 35 + sx) * 0.15
			rig:Reach(s, shoulder + side * sx * 2.2 + up * 2 + tremble, -up)
		end
		rig:Turn("Head", CFrame.Angles(-0.35 * math.sin(math.pi * roar), 0, 0))
	elseif charging then
		-- Les rênes : les deux mains devant lui
		for _, s in { "Left", "Right" } do
			local sx = if s == "Right" then 1 else -1
			local shoulder = if s == "Right" then shoulderR else shoulderL
			rig:Reach(s, shoulder + forward * 3 + side * sx * 0.8 - up * 1.2)
		end
	elseif throwing and pose and (pose.kind == "Gifts" or pose.kind == "Blizzard") then
		-- Bras au ciel : il appelle les cadeaux, ou la tempête
		for _, s in { "Left", "Right" } do
			local sx = if s == "Right" then 1 else -1
			local shoulder = if s == "Right" then shoulderR else shoulderL
			rig:Reach(s, shoulder + up * (3.5 * windup) + side * sx * (1.5 - windup * 0.6) - up * (1 - windup) * 2)
		end
	elseif throwing and pose then
		-- Lancer (boule de neige, sucre d'orge) : le bras droit part en arrière, puis fouette vers l'avant
		local swing = if t < pose.impact then windup else 1 - smooth((t - pose.impact) / 0.35)
		local back = if t < pose.impact then swing else -1
		rig:Reach("Right", shoulderR + up * (1.5 + swing) - forward * 2.5 * back + side * 0.6)
		rig:Reach("Left", shoulderL + forward * 2 - side * 0.8 - up * 0.5)
	elseif dizzy then
		-- Étourdi : bras ballants qui tournent
		for _, s in { "Left", "Right" } do
			local sx = if s == "Right" then 1 else -1
			local shoulder = if s == "Right" then shoulderR else shoulderL
			local a = now * 5 + sx
			rig:Reach(s, shoulder + side * sx * 1.8 - up * 2.5 + forward * math.sin(a) * 1.2)
		end
	else
		-- En garde, il respire et rebondit sur ses bottes
		local breath = math.sin(now * 3) * 0.25
		for _, s in { "Left", "Right" } do
			local sx = if s == "Right" then 1 else -1
			local shoulder = if s == "Right" then shoulderR else shoulderL
			rig:Reach(s, shoulder + side * sx * 1.6 - up * (2.2 - breath) + forward * 0.8, -up + side * sx)
		end
		rig:Turn("UpperTorso", CFrame.Angles(breath * 0.1, 0, 0))
	end
	rig:Apply()
end

-- ------------------------------------------------------------------ attaques
local function onAttack(f: Fight, message)
	local kind = message.kind
	local start, impact = message.start, message.impact
	f.pose = { kind = kind, start = start, impact = impact or start + 1 }
	sfx(f, "SantaWarn")
	if kind == "Gifts" then
		local radius = message.radius
		for _, drop in message.drops do
			keep(f, Zones.Circle(drop.at, radius, start, drop.impact))
			local gift = keep(f, SantaProps.Gift(radius * 0.7))
			local spin = math.random() * math.pi * 2
			local connection
			connection = RunService.RenderStepped:Connect(function()
				local t = serverNow()
				if not gift.Parent then
					connection:Disconnect()
					return
				end
				-- Il tombe pendant la dernière seconde, puis éclate en neige et en confettis
				local k = math.clamp(1 - (drop.impact - t) / 1, 0, 1)
				gift:PivotTo(
					CFrame.new(drop.at + Vector3.new(0, 70 * (1 - k * k), 0)) * CFrame.Angles(0, spin + t * 2, 0)
				)
				if t >= drop.impact then
					connection:Disconnect()
					sfx(f, "SantaGift")
					shakeNear(drop.at, FEEL.Gift)
					Fx.GroundBurst(drop.at, radius, radius * 2.4, SNOW, 0.6)
					Fx.Impact(drop.at + Vector3.new(0, 1, 0), 1)
					task.delay(0.6, function()
						gift:Destroy()
					end)
				end
			end)
		end
	elseif kind == "Snowball" then
		local a, b = message.a, message.b
		keep(f, Zones.Band(a, b, message.radius * 2, start, impact))
		sfxAt(f, impact, "SantaRoll")
		local ball = keep(f, SantaProps.Snowball(message.radius))
		local unit = (b - a).Unit
		local length = (b - a).Magnitude
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = serverNow()
			if not ball.Parent then
				connection:Disconnect()
				return
			end
			local s = math.clamp((t - impact) * message.speed, 0, length)
			local roll = CFrame.fromAxisAngle(unit:Cross(Vector3.yAxis), -s / message.radius)
			-- Elle attend au bord de la piste pendant l'avertissement, puis elle roule
			ball:PivotTo(CFrame.new(a + unit * s) * roll)
			if s > 0 then
				shakeNear(a + unit * s, FEEL.Snowball, 0.15)
			end
			if s >= length then
				connection:Disconnect()
				Fx.GroundBurst(b, message.radius * 2, message.radius * 4, SNOW, 0.6)
				ball:Destroy()
			end
		end)
	elseif kind == "Sleigh" then
		keep(f, Zones.Band(message.a, message.b, message.width, start, impact))
	elseif kind == "Cane" then
		local from, to = message.from, message.to
		keep(f, Zones.Band(from, to, message.width * 2, start, impact))
		sfxAt(f, impact, "SantaWhoosh", 1.3)
		local length = 5
		local cane = keep(f, SantaProps.Cane(length))
		local out = message.outTime
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = serverNow()
			if not cane.Parent then
				connection:Disconnect()
				return
			end
			local k = (t - impact) / out
			if k > 2 then
				connection:Disconnect()
				cane:Destroy()
				return
			end
			local reach = if k <= 0 then 0 elseif k <= 1 then smooth(k) else smooth(2 - k)
			local at = from:Lerp(to, reach) + Vector3.new(0, 3, 0)
			cane:PivotTo(CFrame.new(at) * CFrame.Angles(0, t * 18, 0))
		end)
	elseif kind == "Blizzard" then
		keep(f, Zones.Storm(message.at, message.radius, message.safes, message.safeRadius, start, impact))
		sfxAt(f, impact, "SantaStorm")
		local lanterns = {}
		for _, safe in message.safes do
			local lantern = keep(f, SantaProps.Lantern())
			lantern:PivotTo(CFrame.new(safe))
			table.insert(lanterns, lantern)
		end
		task.delay(math.max(impact - serverNow(), 0), function()
			if fight ~= f then
				return
			end
			-- Le souffle glacé : un grand mur de neige qui balaie la piste, sauf autour des lanternes
			if mine(f) or near(f.center) then
				ImpactFx.Shake(FEEL.Blizzard.Strength, FEEL.Blizzard.Time)
				ImpactFx.Flash(FEEL.Blizzard.Flash, FEEL.Blizzard.Time, SNOW)
			end
			local wave = Fx.GroundBurst(message.at, 4, message.radius * 2.2, SNOW, 0.9)
			wave.Material = Enum.Material.Snow
			for _ = 1, 10 do
				local a = math.random() * math.pi * 2
				local r = math.random() * message.radius
				Fx.GroundBurst(message.at + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), 2, 9, SNOW, 0.7)
			end
			task.delay(0.8, function()
				for _, lantern in lanterns do
					lantern:Destroy()
				end
			end)
		end)
	end
end

-- ------------------------------------------------------------------ cloches dorées
local function addBell(f: Fight, message)
	local model = SantaProps.Bell()
	local zone = Zones.Circle(message.at, Santa.Bell.Radius, serverNow(), message.ends)
	local born = os.clock()
	-- Repérable de partout (D148) : un faisceau doré qui monte vers le ciel, et « TOUCH! » au-dessus de la cloche
	local beam = Instance.new("Part")
	beam.Name = "BellBeam"
	beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CanTouch = true, false, false, false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = GOLD
	beam.Transparency = 0.55
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(60, 1.6, 1.6)
	beam.CFrame = CFrame.new(message.at + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Parent = model
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(150, 70)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 7.5, 0)
	tag.AlwaysOnTop = true
	tag.LightInfluence = 0
	tag.Adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	tag.Parent = model
	local tagText = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = Texts.Get("Santa.BellTag"),
		TextColor3 = GOLD,
		Parent = tag,
	})
	f.bells[message.id] = { model = model, zone = zone, at = message.at, born = born, beam = beam }
	if mine(f) and not banner.Visible then
		showBanner(Texts.Get("Santa.BellNew"), 1.6)
	end
	-- Elle tombe du ciel, puis flotte et tourne
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			connection:Disconnect()
			return
		end
		local t = os.clock() - born
		local drop = math.max(1 - t / 0.4, 0)
		model:PivotTo(
			CFrame.new(message.at + Vector3.new(0, 0.6 + math.sin(t * 3) * 0.4 + drop * drop * 30, 0))
				* CFrame.Angles(0, t * 1.5, math.sin(t * 5) * 0.2)
		)
		-- Le faisceau reste droit (le modèle tourne) et pulse ; l'étiquette rebondit
		beam.CFrame = CFrame.new(message.at + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		beam.Transparency = 0.45 + 0.2 * math.sin(t * 6)
		tag.StudsOffsetWorldSpace = Vector3.new(0, 7.5 + math.abs(math.sin(t * 4)) * 0.8, 0)
		tagText.TextTransparency = 0
	end)
end

local function removeBell(f: Fight, id: number, taken: boolean)
	local bell = f.bells[id]
	if not bell then
		return
	end
	f.bells[id] = nil
	bell.zone:Destroy()
	if taken then
		sfx(f, "SantaBell")
		if mine(f) then
			ImpactFx.Flash(FEEL.Flash.Bell, FEEL.Flash.Time, GOLD)
		end
		Fx.Impact(bell.at + Vector3.new(0, 3, 0), 1.6)
		Fx.GroundBurst(bell.at, 2, 12, GOLD, 0.5)
		Fx.Float(bell.at + Vector3.new(0, 6, 0), Texts.Get("Santa.Ding"), GOLD, 150)
		-- La cloche frappe Santa : un rayon doré de la cloche jusqu'à lui (D148, on voit d'où viennent ses dégâts)
		Fx.Beam(bell.at + Vector3.new(0, 3, 0), f.body.Position)
		bell.model:Destroy()
	else
		for _, p in bell.model:GetDescendants() do
			if p:IsA("BasePart") then
				Fx.FadeOut(p, 0.4)
			end
		end
		Debris:AddItem(bell.model, 0.5)
	end
end

-- Flèche au bord de l'écran vers la cloche la plus proche quand elle est hors champ (D148)
pointToBell = function(f: Fight, now: number)
	local camera = workspace.CurrentCamera
	local root = rootOf(f.player)
	local best, distance = nil, math.huge
	if root and not f.finale and not f.ended then
		for _, bell in f.bells do
			local d = (bell.at - root.Position).Magnitude
			if d < distance then
				best, distance = bell, d
			end
		end
	end
	if not best or not camera then
		bellArrow.Visible = false
		return
	end
	local point, onScreen = camera:WorldToViewportPoint(best.at + Vector3.new(0, 3, 0))
	local size = camera.ViewportSize
	if onScreen and point.X > 0 and point.X < size.X and point.Y > 0 and point.Y < size.Y then
		bellArrow.Visible = false
		return
	end
	-- Derrière la caméra, la projection est inversée : on la retourne autour du centre
	local center = size / 2
	local direction = Vector2.new(point.X, point.Y) - center
	if point.Z < 0 then
		direction = -direction
	end
	if direction.Magnitude < 1 then
		direction = Vector2.new(0, 1)
	end
	direction = direction.Unit
	local margin = 60
	local scale = math.min(
		(center.X - margin) / math.max(math.abs(direction.X), 1e-3),
		(center.Y - margin) / math.max(math.abs(direction.Y), 1e-3)
	)
	local at = center + direction * scale
	bellArrow.Position = UDim2.fromOffset(at.X, at.Y)
	bellArrow.Rotation = math.deg(math.atan2(direction.Y, direction.X))
	bellArrow.TextSize = 54 + 8 * math.sin(now * 8)
	bellArrow.TextScaled = false
	bellArrow.Visible = true
end

-- ------------------------------------------------------------------ début et fin
local function clear(f: Fight)
	for _, thing in f.things do
		pcall(function()
			thing:Destroy()
		end)
	end
	table.clear(f.things)
	for id in f.bells do
		removeBell(f, id, false)
	end
	if f.sleigh then
		f.sleigh:Destroy()
		f.sleigh = nil
	end
	if f.rig then
		f.rig:Release()
	end
	if fight == f then
		fight = nil
	end
	if mine(f) then
		hud.Visible = false
		banner.Visible = false
		goalLabel.Visible = false
		bellArrow.Visible = false
	end
	if SoundController then
		SoundController.SetArena(false)
	end
end

local handlers = {}

-- Santa retombe d'un saut (ou freine au bout de sa charge) : gerbe de neige, secousse pour qui est près
local function onLanding(f: Fight, move: Move, cfg: { Distance: number, Strength: number, Flash: number? })
	if move.arrive < serverNow() - 0.2 then
		return -- déjà retombé (spectateur qui arrive en plein combat)
	end
	task.delay(math.max(move.arrive - serverNow(), 0), function()
		if fight ~= f or f.move ~= move or f.finale or f.ended then
			return
		end
		Fx.GroundBurst(move.to, 2, if move.style == "Charge" then 8 else 11, SNOW, 0.5)
		shakeNear(move.to, cfg)
		if cfg.Flash and mine(f) then
			ImpactFx.Flash(cfg.Flash, FEEL.Flash.Time, SNOW)
		end
	end)
end

function handlers.Start(message)
	local model = message.boss
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model.PrimaryPart then
		return
	end
	if fight then
		clear(fight)
	end
	local body = model.PrimaryPart :: BasePart
	local f: Fight = {
		player = message.player,
		model = model,
		body = body,
		pivotFromBody = body.CFrame:ToObjectSpace(model:GetPivot()),
		rig = BossRig.new(model),
		center = message.center,
		edge = message.edge,
		move = { from = message.from, to = message.to, start = message.start, arrive = message.arrive, style = "Hop" },
		dizzyUntil = 0,
		hitAt = -math.huge,
		roarAt = -math.huge,
		hp = message.hp or Santa.Health,
		beatAt = 0,
		pose = nil,
		finale = false,
		ended = false,
		won = nil,
		endedAt = 0,
		things = {},
		bells = {},
		sleigh = nil,
	}
	fight = f
	-- Son entrée : il saute sur la glace, qui tremble à l'arrivée
	onLanding(f, f.move, if message.join then FEEL.Land else FEEL.Intro)
	if SoundController and (mine(f) or near(f.center)) then
		SoundController.SetArena(true)
	end
	if mine(f) then
		hud.Visible = true
		setBar(hpFill, message.hp, message.maxHp)
		setBar(bossFill, 1, 1)
		roundLabel.Text = ""
		if not message.join then
			showBanner(Texts.Get("Santa.Intro"), message.intro)
		end
	end
end

function handlers.Move(message)
	local f = fight
	if f then
		local move = {
			from = message.from,
			to = message.to,
			start = message.start,
			arrive = message.arrive,
			style = message.style,
		}
		f.move = move
		onLanding(f, move, FEEL.Land)
		sfxAt(f, message.start, if message.style == "Charge" then "SantaCharge" else "SantaWhoosh", 0.8)
		-- La charge : il tire son traîneau sous lui
		if message.style == "Charge" then
			local sleigh = keep(f, SantaProps.Sleigh(1.2))
			local connection
			connection = RunService.RenderStepped:Connect(function()
				local t = serverNow()
				if not sleigh.Parent or t > message.arrive + 0.3 then
					connection:Disconnect()
					sleigh:Destroy()
					return
				end
				local feet = bossFeet(f, t)
				local dir = (message.to - message.from) * Vector3.new(1, 0, 1)
				sleigh:PivotTo(CFrame.lookAt(feet, feet + dir) * CFrame.new(0, 0, 2.5))
				if t > message.start then
					shakeNear(feet, FEEL.Sleigh, 0.15)
				end
				if math.random() < 0.5 then
					Fx.GroundBurst(feet, 1, 5, SNOW, 0.4)
				end
			end)
		end
	end
end

function handlers.Round(message)
	local f = fight
	if not f then
		return
	end
	-- Manches 2 et 3 : il enrage (double biceps tremblant, la glace tremble, l'image rougit)
	if message.round > 1 then
		f.roarAt = os.clock()
		sfx(f, "SantaCharge", 0.6)
		Fx.GroundBurst(bossFeet(f, serverNow()), 3, 16, RED, 0.6)
		if mine(f) or near(f.center) then
			ImpactFx.Shake(FEEL.Enrage.Strength, FEEL.Enrage.Time)
			ImpactFx.Flash(FEEL.Enrage.Flash, FEEL.Enrage.TintTime, FEEL.Enrage.Tint)
		end
	end
	if not mine(f) then
		return
	end
	roundLabel.Text = Texts.Get("Santa.Round", { round = message.round, rounds = message.rounds })
	goalLabel.Visible = true
	setBar(bossFill, message.bossHp, message.maxHp)
	if message.round == 1 then
		showBanner(Texts.Get("Santa.BellHint"), 3.5)
	else
		showBanner(Texts.Get("Santa.Enraged"), 3, RED)
	end
end

function handlers.Attack(message)
	if fight then
		onAttack(fight, message)
	end
end

function handlers.Dizzy(message)
	local f = fight
	if not f then
		return
	end
	f.dizzyUntil = message.ends
	keep(
		f,
		Fx.Stars(function()
			return f.body.Position + Vector3.new(0, f.body.Size.Y / 2 + 1, 0)
		end, message.ends)
	)
	Fx.Impact(f.body.Position, 1.5)
	sfx(f, "SantaDizzy")
	if mine(f) then
		showBanner(Texts.Get("Santa.Dizzy"), 2)
	end
end

function handlers.Bell(message)
	if fight then
		addBell(fight, message)
	end
end

function handlers.BellGone(message)
	if fight then
		removeBell(fight, message.id, message.taken == true)
	end
end

function handlers.Hit(message)
	local f = fight
	if not f then
		return
	end
	local root = rootOf(f.player)
	sfx(f, "SantaHurt")
	if root then
		Fx.Float(root.Position + Vector3.new(0, 4, 0), Texts.Get("Santa.Damage", { damage = message.damage }), RED)
		Fx.GroundBurst(root.Position - Vector3.new(0, 2.5, 0), 2, 7, SNOW, 0.4)
	end
	if mine(f) then
		f.hp = message.hp
		setBar(hpFill, message.hp, Santa.Health)
		ImpactFx.Hurt(FEEL.HurtVignette)
		ImpactFx.Shake(FEEL.Hit * math.min((message.damage or 20) / 20, 1.5), FEEL.ShakeTime)
	end
end

function handlers.BossHit(message)
	local f = fight
	if not f then
		return
	end
	f.hitAt = os.clock()
	sfx(f, "SantaPunch")
	Fx.Float(
		f.body.Position + Vector3.new(0, f.body.Size.Y / 2 + 2, 0),
		Texts.Get("Santa.Damage", { damage = message.damage }),
		GOLD,
		150
	)
	Fx.Impact(f.body.Position + Vector3.new(0, 2, 0), 1.3)
	Fx.GroundBurst(bossFeet(f, serverNow()), 2, 9, GOLD, 0.45)
	if mine(f) then
		setBar(bossFill, message.hp, message.maxHp)
		ImpactFx.Flash(FEEL.Flash.BossHit, FEEL.Flash.Time, GOLD)
		ImpactFx.Shake(FEEL.BossHit, FEEL.ShakeTime)
	end
end

function handlers.Finale(message)
	local f = fight
	if not f then
		return
	end
	f.finale = true
	f.pose = nil
	for id in f.bells do
		removeBell(f, id, false)
	end
	if (message.attempt or 0) == 0 then
		sfx(f, "SantaCrowd", 1.1)
	end
	if mine(f) then
		goalLabel.Visible = false
		bellArrow.Visible = false
		roundLabel.Text = Texts.Get("Santa.FinaleTitle")
		-- Téléphone debout : l'annonce couvrait la consigne, le compteur et Stop ; le titre du mini-jeu dit déjà quoi faire
		if not Ui.isPhonePortrait() then
			showBanner(Texts.Get(if (message.attempt or 0) == 0 then "Santa.FinaleCall" else "Santa.FinaleRetry"), 2.5)
		end
	end
end

function handlers.FinaleFall(message)
	local f = fight
	if mine(f) and f then
		f.hp = message.hp
		setBar(hpFill, message.hp, Santa.Health)
		ImpactFx.Hurt(FEEL.HurtVignette)
		ImpactFx.Shake(FEEL.Hit, FEEL.ShakeTime)
		showBanner(Texts.Get("Santa.FinaleFall"), 2, RED)
	end
end

function handlers.End(message)
	local f = fight
	if not f then
		return
	end
	f.ended = true
	f.won = message.won == true
	f.endedAt = os.clock()
	f.finale = false
	if mine(f) then
		showBanner(Texts.Get(if f.won then "Santa.Win" else "Santa.Lose"), message.delay, if f.won then GOLD else RED)
		ImpactFx.Flash(FEEL.Flash.Win, FEEL.Enrage.TintTime, if f.won then FEEL.WinTint else FEEL.LoseTint)
		ImpactFx.Shake(if f.won then FEEL.Intro.Strength else FEEL.Hit, FEEL.Enrage.Time)
	end
	if f.won then
		sfx(f, "SantaCrowd")
		-- Pluie de confettis dorés et de neige
		for k = 1, 8 do
			task.delay(k * 0.15, function()
				local a = math.random() * math.pi * 2
				local at = f.center + Vector3.new(math.cos(a), 0, math.sin(a)) * math.random() * f.edge * 0.6
				Fx.Impact(at + Vector3.new(0, 6, 0), 1.2)
			end)
		end
	end
	task.delay(message.delay or Santa.EndDelay, function()
		if fight == f then
			clear(f)
		end
	end)
end

-- ------------------------------------------------------------------ glace glissante
-- Juste après les commandes de Roblox (qui donnent la direction voulue), on remplace le pas du joueur par une
-- vitesse qui suit cette direction avec retard : on prend de l'élan, on glisse dans les virages et avant de s'arrêter.
local slide = Vector3.zero

local function iceStep(dt: number)
	local f = fight
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(localPlayer)
	local onIce = f ~= nil
		and mine(f)
		and not f.ended
		and not f.finale
		and humanoid ~= nil
		and humanoid.WalkSpeed > 0
		and root ~= nil
		and ((root.Position - f.center) * Vector3.new(1, 0, 1)).Magnitude <= f.edge + Santa.Ice.EdgeMargin
	if not onIce or not humanoid then
		slide = Vector3.zero
		return
	end
	local wanted = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	local rate = if wanted.Magnitude > 0.05 then Santa.Ice.Grip else Santa.Ice.Glide
	slide = slide:Lerp(wanted, 1 - math.exp(-rate * dt))
	if slide.Magnitude > 1 then
		slide = slide.Unit
	end
	humanoid:Move(if slide.Magnitude < Santa.Ice.Stop then Vector3.zero else slide, false)
end

-- Le combat en cours (l'activité de la finale y trouve le modèle de Santa)
function SantaController.Current(): Model?
	return if fight then fight.model else nil
end

function SantaController.Init(controllers)
	SoundController = controllers.SoundController
end

function SantaController.Start()
	buildGui()
	RunService:BindToRenderStep("SantaIce", Enum.RenderPriority.Input.Value + 1, iceStep)
	Remotes.SantaUpdate.OnClientEvent:Connect(function(message)
		if typeof(message) ~= "table" then
			return
		end
		local handler = handlers[message.state]
		if handler then
			handler(message)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local f = fight
		if f then
			local now = os.clock()
			renderBoss(f, now)
			-- Vie basse : le bord de l'écran bat en rouge
			if
				mine(f)
				and not f.ended
				and f.hp / Santa.Health <= FEEL.LowHealth
				and now - f.beatAt >= FEEL.Heartbeat
			then
				f.beatAt = now
				ImpactFx.Vignette(FEEL.HeartbeatVignette)
			end
			if mine(f) then
				pointToBell(f, now)
			end
		end
	end)
	-- Le joueur qui reçoit un message alors que son combat est déjà fini (rare) : rien ne reste affiché
	localPlayer.CharacterRemoving:Connect(function()
		local f = fight
		if mine(f) and f and f.ended then
			clear(f)
		end
	end)
end

return SantaController
