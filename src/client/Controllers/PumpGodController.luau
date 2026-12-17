-- Combat du Dieu du Pump au Colisée, côté client (D90, D91, D92). Le serveur (PumpGodService) décide de tout ; ici on
-- montre ce qu'il annonce (Remotes.PumpGodUpdate), à l'heure du serveur :
-- - zones au sol (PumpGod/Zones) et ce qui frappe ou sert à frapper (PumpGod/Fx) : éclairs, haltère, onde, cône,
--   javelot, disques dorés, cercle sacré, rayon de Mog ;
-- - le dieu animé (PumpGod/God) : glissades, poses d'attaque, essoufflement, recul, éjection, moquerie ;
-- - pour le combattant : vie du joueur et du dieu en bas de l'écran, bouton FLEX (F / Y à la manette) dont le texte
--   dit ce qu'il va faire, bouton ROULADE (Q / Ctrl gauche / X), conseils la première fois, flash rouge et petite
--   secousse quand il est touché (jamais de zoom) ;
-- - le combattant animé (PumpGod/Fighter, D138) : coups de poing, revers, ramasser et lancer le disque, pose sacrée,
--   rayon, roulade, coup reçu ; et tout le corps pendant la finale ;
-- - manches (titre, vie rendue, dieu géant en manche 3), finale « Suplex olympien » refaite (D138 : trois temps sur
--   des anneaux qui se referment, FLEX au bon moment pour agripper le dieu à genoux, puis le soulever en trois
--   poussées ; au-dessus de la tête, la barre du dieu devient la jauge de lancer : FLEX ou glisser vers le haut quand
--   elle est au sommet), victoire en constellation ;
-- - sons (Config/Sounds.luau, PumpGod*) et musique de boss pendant le combat (SoundController.SetArena) ; caméra
--   en plans successifs pendant la finale (large, épaule, côté, contre-plongée, puis elle suit le dieu au ciel), puis
--   vers le ciel (la constellation) à la victoire ; carte de récompense (D93) ;
-- - pour les spectateurs proches : le même combat, un bandeau avec le nom du combattant, et le bouton ENCOURAGER avec
--   la jauge de la foule (jamais montrée au combattant) ; ce que fait la foule (amphore, pétales, chant) se voit sur la
--   piste.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Format = require(ReplicatedStorage.Shared.Format)
local PumpGod = require(ReplicatedStorage.Shared.Config.PumpGod)
local Ascension = require(ReplicatedStorage.Shared.Config.Ascension)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Fighter = require(script.Parent.Parent.PumpGod.Fighter)
local Fx = require(script.Parent.Parent.PumpGod.Fx)
local ShopArt = require(script.Parent.Parent.ShopArt)
local God = require(script.Parent.Parent.PumpGod.God)
local Ui = require(script.Parent.Parent.Ui)
local Zones = require(script.Parent.Parent.PumpGod.Zones)

local player = Players.LocalPlayer
local ROLL = PumpGod.Roll
local ROLL_KEYS = { Enum.KeyCode.Q, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonX }
local FLEX_KEYS = { Enum.KeyCode.F, Enum.KeyCode.ButtonY }
local GOLD = Fx.Gold
local RED = Color3.fromRGB(255, 80, 60)
local BOSS_COLOR = Color3.fromRGB(255, 140, 40) -- barre du dieu (et du soulevé en finale)
-- Barres de vie en bas au centre : le haut de l'écran est pris par le Mog, le Cash et l'objectif ; au téléphone, le
-- joystick est à gauche et les boutons à droite. Téléphone en portrait : les barres montent au-dessus des boutons
-- (l'écran est trop étroit pour les mettre entre le joystick et FLEX)
local HUD_LOW = UDim2.new(0.5, 0, 1, -18)
local BOSS_LOW = UDim2.new(0.5, 0, 1, -60)
local HUD_HIGH = UDim2.new(0.5, 0, 1, -212)
local BOSS_HIGH = UDim2.new(0.5, 0, 1, -250)
local PHONE_BAR_SHIFT = -52
local hudHome = HUD_LOW

type Fight = {
	fighter: Player,
	center: Vector3,
	maxHp: number,
	hp: number,
	god: any?,
	ended: boolean,
	zones: { [number]: { Destroy: () -> () } },
	things: { Instance },
	effects: { { Destroy: (any) -> () } },
	javelins: { [number]: any },
	discs: { [number]: any },
	discAt: { [number]: Vector3 },
	carrying: number?,
	sacred: { id: number, at: Vector3, radius: number, fx: any }?,
	windedUntil: number,
	beatFrom: number, -- fenêtre du 3e coup en rythme (heure locale)
	beatTo: number,
	tips: { [string]: boolean },
	round: number,
	-- Finale (D138) : phase "Intro", "Grip", "Lift", "Aim", "Fall" ou "Throw" ; step poussées réussies sur steps ;
	-- anneau en cours (se referme à beatAt en lead secondes, marge beatWindow, heure du serveur) ; jauge de lancer ;
	-- pose : ce que le combattant fait (PumpGod/Fighter) ; shot : plan de caméra (change à chaque poussée réussie)
	finale: {
		beatStart: number,
		base: CFrame?,
		phase: string,
		step: number,
		steps: number,
		beatAt: number,
		lead: number,
		beatWindow: number,
		aimStart: number,
		aimEnds: number,
		period: number,
		window: number,
		pose: Fighter.FinaleState,
		shot: number,
		cut: boolean,
		ring: { at: number, good: boolean }?, -- dernier anneau jugé (il éclate en or ou en rouge)
	}?,
	chantFx: { Destroy: (any) -> () }?,
	amphora: { id: number, fx: { Destroy: (any) -> () } }?,
	chant: boolean,
	crowd: number, -- jauge de la foule (spectateurs seulement)
	crowdStep: number,
	cheersLeft: number,
}

local fight: Fight? = nil
local rollReadyAt = 0
local rolling = false
local flexHeld: InputObject? = nil
-- Finale : lancer aussi au clavier avec la flèche du haut (ou W / Z)
local THROW_KEYS = { Enum.KeyCode.Up, Enum.KeyCode.W, Enum.KeyCode.Z, Enum.KeyCode.DPadUp }
local swipe: { input: InputObject, y: number, done: boolean }? = nil -- doigt posé (finale : glisser vers le haut = lancer)
local tapPop = 0 -- dernier appui compté (le bouton FLEX rebondit)

-- Interface
local gui: ScreenGui
local hud: Frame
local hpFill: Frame
local hpText: TextLabel
local bossBar: Frame
local bossFill: Frame
local rollButton: TextButton
local rollShade: Frame
local flexButton: TextButton
local flexStroke: UIStroke
local flexScale: UIScale
local banner: TextLabel
local flash: Frame
local cheerButton: TextButton
local cheerFill: Frame
local cheerLeft: TextLabel
local cheerPop = 0
local punch: { at: number, amount: number, base: number }? = nil -- à-coup de caméra en cours (punchCamera)
local beatRing: Frame
local beatTarget: UIStroke
local beatCloser: Frame
local beatCloserStroke: UIStroke
local beatScale: UIScale
local beatLabel: TextLabel
local beatPips: { Frame } = {}
local rewardCard: Frame
local rewardTitle: TextLabel
local rewardLines: TextLabel
local SoundController
local SprintController
-- Caméra posée par le combat (finale, victoire) : on rend la main à Roblox à la fin
local cinematicUntil = 0

local PumpGodController = {}

local function mine(): boolean
	return fight ~= nil and fight.fighter == player and not fight.ended
end

local function near(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < Balance.Colosseum.FireRange * 1.5
end

local function rootOf(who: Player): BasePart?
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function showBanner(text: string, time: number)
	banner.Text = text
	-- Finale : au-dessus de l'anneau, qui la couvrait
	local high = fight ~= nil and fight.finale ~= nil and not fight.ended
	if high then
		-- Téléphone couché : tout en haut, l'écran est bas
		local short = gui.AbsoluteSize.Y < 500
		banner.Position = if short then UDim2.new(0.5, 0, 0, 26) else UDim2.fromScale(0.5, 0.14)
	else
		banner.Position = UDim2.fromScale(0.5, 0.3)
	end
	banner.Visible = true
	local stamp = os.clock()
	banner:SetAttribute("Stamp", stamp)
	task.delay(time, function()
		if banner:GetAttribute("Stamp") == stamp then
			banner.Visible = false
		end
	end)
end

-- Conseil la première fois qu'une façon de frapper apparaît dans ce combat
local function tip(key: string)
	local current = fight
	if current and current.fighter == player and not current.tips[key] then
		current.tips[key] = true
		showBanner(Texts.Get("PumpGod.Tip." .. key), 4)
	end
end

-- Petite secousse de caméra (décalage du Humanoid, revient toujours à zéro ; aucun zoom)
local function shake(strength: number, time: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - start) / time
		if k >= 1 or not humanoid.Parent then
			humanoid.CameraOffset = Vector3.zero
			connection:Disconnect()
			return
		end
		local a = strength * (1 - k)
		humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * a
	end)
end

local function shakeIfNear(at: Vector3, distance: number, strength: number)
	local root = rootOf(player)
	if mine() and root and (root.Position - at).Magnitude < distance then
		shake(strength, 0.25)
	end
end

-- Effet sonore du combat (Config/Sounds.luau) pour le combattant et les spectateurs proches
local function sfx(name: string, pitch: number?)
	local current = fight
	if SoundController and current and (current.fighter == player or near(current.center)) then
		SoundController.Play(name, pitch)
	end
end

local function sfxAt(time: number, name: string, pitch: number?)
	task.delay(math.max(time - Zones.ServerNow(), 0), sfx, name, pitch)
end

-- Caméra du combat : posée par le jeu (finale, victoire) ou rendue au joueur
local function releaseCamera()
	cinematicUntil = 0
	local camera = workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		-- Derrière le joueur, en légère plongée : la caméra rendue gardait l'angle du ciel (victoire, finale) et passait
		-- sous les gradins, l'écran rempli par une marche
		local root = rootOf(player)
		if root then
			local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			ahead = if ahead.Magnitude > 0.1 then ahead.Unit else Vector3.zAxis
			camera.CFrame = CFrame.lookAt(root.Position - ahead * 9 + Vector3.new(0, 5, 0), root.Position + ahead * 12)
		end
		camera.CameraType = Enum.CameraType.Custom
	end
end

-- Poitrine du dieu, ou un point au-dessus de sa position au sol
local function godChest(current: Fight, fallback: Vector3): Vector3
	if current.god and current.god.model.Parent then
		return current.god:Chest()
	end
	return fallback + Vector3.new(0, 8, 0)
end

-- ------------------------------------------------------------------ roulade
-- Le corps fait un tour complet vers l'avant (rotation locale du torse, rien ne se réplique de ce côté)
local function rollSpin(character: Model)
	local lower = character:FindFirstChild("LowerTorso")
	local joint = lower and lower:FindFirstChild("Root")
	-- AnimationConstraint (avatars actuels, imposé par Roblox à partir de février 2027) ou Motor6D : `Transform` marche
	-- avec les deux, mais doit être écrit après l'Animator, à chaque image (PreSimulation)
	if not joint or not (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then
		return
	end
	local moving = joint :: any
	local start = os.clock()
	local connection
	connection = RunService.PreSimulation:Connect(function()
		local k = (os.clock() - start) / ROLL.Time
		if k >= 1 or not joint.Parent then
			moving.Transform = CFrame.identity
			connection:Disconnect()
			return
		end
		local e = k * k * (3 - 2 * k)
		local tuck = math.sin(k * math.pi)
		moving.Transform = CFrame.new(0, -1.3 * tuck, 0) * CFrame.Angles(-2 * math.pi * e, 0, 0)
	end)
end

local function roll()
	if not mine() or rolling or os.clock() < rollReadyAt then
		return
	end
	local character = player.Character
	local root = rootOf(player)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	rollReadyAt = os.clock() + ROLL.Cooldown
	rolling = true
	Remotes.PumpGodRoll:FireServer()
	sfx("PumpGodRoll")
	local dir = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.1 then
		dir = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	dir = dir.Unit
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local push = Instance.new("LinearVelocity")
	push.Attachment0 = attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	push.PrimaryTangentAxis = Vector3.xAxis
	push.SecondaryTangentAxis = Vector3.zAxis
	push.PlaneVelocity = Vector2.new(dir.X, dir.Z) * (ROLL.Distance / ROLL.Time)
	push.MaxForce = 1e6
	push.Parent = root
	rollSpin(character :: Model)
	Fighter.Play(player, "Roll")
	task.delay(ROLL.Time, function()
		push:Destroy()
		attachment:Destroy()
		rolling = false
	end)
end

-- ------------------------------------------------------------------ bouton FLEX
local function flex(down: boolean)
	if mine() then
		Remotes.PumpGodFlex:FireServer(down)
		if down and fight and fight.finale then
			tapPop = os.clock()
		end
	end
end

-- Finale : lancer le dieu au ciel (même message que FLEX : le serveur juge la jauge)
local function throw()
	local finale = fight and fight.finale
	if mine() and finale and finale.phase == "Aim" then
		Remotes.PumpGodFlex:FireServer(true)
		Remotes.PumpGodFlex:FireServer(false)
	end
end

-- Jauge de lancer (0 en bas, 1 au sommet), comme le serveur
local function aimMeter(finale, t: number): number
	return 0.5 - 0.5 * math.cos((t - finale.aimStart) / finale.period * 2 * math.pi)
end

-- Ce que fera FLEX maintenant (même ordre que le serveur) : texte du bouton, et s'il faut le faire briller
local function flexContext(current: Fight, root: BasePart): (string, boolean)
	local now = Zones.ServerNow()
	local finale = current.finale
	if finale then
		if finale.phase == "Aim" then
			return "PumpGod.SuplexThrow", true
		elseif finale.phase == "Grip" then
			return "PumpGod.SuplexGrab", true
		elseif finale.phase == "Lift" then
			return "PumpGod.SuplexHeave", true
		end
		return "PumpGod.SuplexWait", false
	end
	local parry = PumpGod.Parry.Range * 1.6 * (if current.chant then PumpGod.Crowd.ChantRange else 1)
	for _, shot in current.javelins do
		if shot.flying and now > shot.impact then
			local s = (now - shot.impact) * shot.speed
			local tip_ = shot.at + shot.dir * s
			local ahead = flat(root.Position - shot.at):Dot(shot.dir) - s
			if ahead > -2 and flat(root.Position - tip_).Magnitude < parry then
				return "PumpGod.ParryNow", true
			end
		end
	end
	if now < current.windedUntil and current.god then
		local ground = current.god:Ground(now)
		local reach = if current.round == 3 then PumpGod.Winded.GiantRange else PumpGod.Winded.Range
		if flat(root.Position - ground).Magnitude < reach then
			return "PumpGod.PunchNow", true
		end
	end
	if current.carrying then
		return "PumpGod.ThrowNow", true
	end
	for _, at in current.discAt do
		if flat(root.Position - at).Magnitude < PumpGod.Disc.PickRange then
			return "PumpGod.GrabNow", true
		end
	end
	local sacred = current.sacred
	if sacred and flat(root.Position - sacred.at).Magnitude <= sacred.radius + 0.5 then
		return "PumpGod.HoldNow", true
	end
	return "PumpGod.Flex", false
end

-- ------------------------------------------------------------------ interface
local function setBar(fill: Frame, k: number)
	TweenService:Create(fill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(k, 1) }):Play()
end

local function setHp(hp: number, maxHp: number)
	local k = math.clamp(hp / math.max(maxHp, 1), 0, 1)
	setBar(hpFill, k)
	hpFill.BackgroundColor3 = if k > 0.5
		then Color3.fromRGB(110, 230, 110)
		elseif k > 0.25 then Color3.fromRGB(255, 200, 60)
		else Color3.fromRGB(255, 70, 60)
	hpText.Text = Texts.Get("PumpGod.Health", { hp = math.ceil(hp), max = maxHp })
end

local function hurt()
	flash.BackgroundTransparency = 0.55
	TweenService:Create(flash, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
	task.spawn(function()
		for k = 1, 6 do
			hud.Position = hudHome + UDim2.fromOffset((if k % 2 == 0 then 1 else -1) * (7 - k), 0)
			task.wait(0.03)
		end
		hud.Position = hudHome
	end)
	shake(0.5, 0.3)
	-- Clignote pendant son invincibilité
	local character = player.Character
	if character then
		local stop = os.clock() + PumpGod.HitInvuln
		task.spawn(function()
			while os.clock() < stop and character.Parent do
				local hidden = math.floor(os.clock() * 12) % 2 == 0
				for _, p in character:GetDescendants() do
					if p:IsA("BasePart") then
						p.LocalTransparencyModifier = if hidden then 0.6 else 0
					end
				end
				task.wait(1 / 24)
			end
			for _, p in character:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 0
				end
			end
		end)
	end
end

local function layout()
	local camera = workspace.CurrentCamera
	local size = camera and camera.ViewportSize or Vector2.new(800, 600)
	local phone = Ui.isPhonePortrait()
	local width = math.clamp(size.X * 0.55, 220, 380)
	hud.Size = UDim2.fromOffset(width, if phone then 30 else 34)
	bossBar.Size = UDim2.fromOffset(width, if phone then 24 else 26)
	-- ROULADE au-dessus de FLEX, à gauche du bouton de saut de Roblox et de celui de course (SprintController)
	local tall = not phone and size.X > size.Y and size.Y > 600
	-- Téléphone couché : barres entre le pouce gauche et FLEX (centrées, leur bout passait sous le bouton)
	local shift = if phone or tall or not UserInputService.TouchEnabled then 0 else PHONE_BAR_SHIFT
	hudHome = (if phone then HUD_HIGH else HUD_LOW) + UDim2.fromOffset(shift, 0)
	hud.Position = hudHome
	bossBar.Position = (if phone then BOSS_HIGH else BOSS_LOW) + UDim2.fromOffset(shift, 0)
	cheerButton.Position = if tall then UDim2.new(1, -190, 1, -70) else UDim2.new(1, -110, 1, -40)
	rollButton.Position = if tall then UDim2.new(1, -112, 1, -230) else UDim2.new(1, -112, 1, -120)
	flexButton.Position = if tall then UDim2.new(1, -182, 1, -56) else UDim2.new(1, -110, 1, -22)
end

local function keyHint(button: TextButton, key: string)
	-- Touche du clavier en petit dans le coin (seulement s'il y a un clavier)
	Ui.label({
		Name = "Key",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 2),
		Size = UDim2.fromOffset(22, 18),
		Text = Texts.Get(key),
		TextColor3 = Color3.fromRGB(255, 240, 200),
		Visible = UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled,
		ZIndex = 3,
		Parent = button,
	})
end

-- Spectateur : encourager le combattant (le serveur limite le rythme et le nombre)
local function cheer()
	local current = fight
	if not current or current.ended or current.fighter == player or current.cheersLeft <= 0 then
		return
	end
	Remotes.PumpGodCheer:FireServer()
	cheerPop = os.clock()
end

-- Le spectateur peut-il encourager (combat en cours, assez près de la piste) ?
local function canCheer(current: Fight): boolean
	local root = rootOf(player)
	return not current.ended
		and current.fighter ~= player
		and root ~= nil
		and flat(root.Position - current.center).Magnitude < PumpGod.Crowd.Range
end

local function buildGui()
	gui = Ui.create("ScreenGui", { Name = "PumpGod", ResetOnSpawn = false, DisplayOrder = 4 })
	flash = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 30, 20),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = gui,
	})
	hud = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = hudHome,
		BackgroundColor3 = Color3.fromRGB(25, 20, 35),
		BackgroundTransparency = 0.2,
		Visible = false,
		Parent = gui,
	}, { Ui.corner(UDim.new(0.5, 0)), Ui.stroke(GOLD, 2, 0.1) })
	hpFill = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(110, 230, 110),
		BorderSizePixel = 0,
		Parent = hud,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.new(0, 30, 1, 4),
		Text = Texts.Get("PumpGod.HealthIcon"),
		ZIndex = 2,
		Parent = hud,
	})
	hpText = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.8),
		Text = "",
		ZIndex = 2,
		Parent = hud,
	})
	-- Vie du dieu, juste au-dessus
	bossBar = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -60),
		BackgroundColor3 = Color3.fromRGB(25, 20, 35),
		BackgroundTransparency = 0.2,
		Visible = false,
		Parent = gui,
	}, { Ui.corner(UDim.new(0.5, 0)), Ui.stroke(Color3.fromRGB(255, 120, 60), 2, 0.1) })
	bossFill = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BOSS_COLOR,
		BorderSizePixel = 0,
		Parent = bossBar,
	}, { Ui.corner(UDim.new(0.5, 0)), Ui.gradient(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 110, 30)) })
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		Text = Texts.Get("PumpGod.Name"),
		ZIndex = 2,
		Parent = bossBar,
	})
	banner = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.new(0.86, 0, 0, 44),
		Text = "",
		TextColor3 = GOLD,
		Visible = false,
		Parent = gui,
	})
	Ui.create("UITextSizeConstraint", { MaxTextSize = 30, Parent = banner })
	rollButton = Ui.button({
		Name = "Roll",
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(78, 78),
		BackgroundColor3 = Color3.fromRGB(255, 90, 70),
		Text = Texts.Get("PumpGod.Roll"),
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(Color3.new(1, 1, 1), 2, 0.1).Parent = rollButton
	keyHint(rollButton, "PumpGod.KeyRoll")
	-- Voile sombre qui se vide pendant la recharge
	rollShade = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Parent = rollButton,
	}, { Ui.corner() })
	flexButton = Ui.button({
		Name = "Flex",
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(90, 90),
		BackgroundColor3 = Color3.fromRGB(255, 175, 35),
		TextColor3 = Color3.fromRGB(40, 25, 10),
		Text = Texts.Get("PumpGod.Flex"),
		Visible = false,
		Parent = gui,
	})
	flexStroke = Ui.stroke(Color3.new(1, 1, 1), 3, 0.1)
	flexStroke.Parent = flexButton
	flexScale = Ui.create("UIScale", { Parent = flexButton })
	keyHint(flexButton, "PumpGod.KeyFlex")
	rollButton.Activated:Connect(roll)
	-- FLEX se maintient (pose sacrée) : appui et relâché
	flexButton.InputBegan:Connect(function(input)
		if
			(input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1)
			and not flexHeld
		then
			flexHeld = input
			flex(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == flexHeld then
			flexHeld = nil
			flex(false)
		end
	end)
	-- Carte de récompense de la victoire (D93) : au centre, se ferme seule ou d'un appui
	rewardCard = Ui.panel({
		Name = "Reward",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(0.8, 0, 0, 240),
		Visible = false,
		Parent = gui,
	})
	Ui.create("UISizeConstraint", { MaxSize = Vector2.new(440, 240), Parent = rewardCard })
	rewardTitle = Ui.label({
		Position = UDim2.fromScale(0.05, 0.06),
		Size = UDim2.fromScale(0.9, 0.22),
		Text = Texts.Get("PumpGod.RewardTitle"),
		TextColor3 = GOLD,
		Parent = rewardCard,
	})
	rewardLines = Ui.label({
		Position = UDim2.fromScale(0.07, 0.32),
		Size = UDim2.fromScale(0.86, 0.6),
		Text = "",
		TextWrapped = true,
		Parent = rewardCard,
	})
	Ui.create("UITextSizeConstraint", { MaxTextSize = 22, Parent = rewardLines })
	rewardCard.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			rewardCard.Visible = false
		end
	end)
	-- Spectateurs : ENCOURAGER, avec la jauge de la foule dessous
	cheerButton = Ui.button({
		Name = "Cheer",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -110, 1, -40),
		Size = UDim2.fromOffset(120, 64),
		BackgroundColor3 = Color3.fromRGB(255, 120, 170),
		Text = Texts.Get("PumpGod.Cheer"),
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(Color3.new(1, 1, 1), 3, 0.1).Parent = cheerButton
	keyHint(cheerButton, "PumpGod.KeyFlex")
	local gauge = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 6),
		Size = UDim2.new(1, 0, 0, 10),
		BackgroundColor3 = Color3.fromRGB(25, 20, 35),
		BackgroundTransparency = 0.2,
		Parent = cheerButton,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	cheerFill = Ui.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		Parent = gauge,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	cheerLeft = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.new(1.3, 0, 0, 18),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 240, 200),
		Parent = cheerButton,
	})
	cheerButton.Activated:Connect(cheer)
	Ui.watchViewport(layout)
	-- Finale : anneau blanc qui se referme sur la cible dorée ; FLEX quand ils se touchent (au-dessus du dieu)
	beatRing = Ui.create("Frame", {
		Name = "BeatRing",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromScale(0.32, 0.32),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}, {
		Ui.create("UIAspectRatioConstraint", { AspectRatio = 1 }),
		Ui.create("UISizeConstraint", { MaxSize = Vector2.new(230, 230), MinSize = Vector2.new(120, 120) }),
	})
	local target = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GOLD,
		BackgroundTransparency = 0.85,
		Parent = beatRing,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	beatTarget = Ui.stroke(GOLD, 7, 0)
	beatTarget.Parent = target
	beatCloser = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = beatRing,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	beatCloserStroke = Ui.stroke(Color3.new(1, 1, 1), 5, 0)
	beatCloserStroke.Parent = beatCloser
	beatScale = Instance.new("UIScale")
	beatScale.Parent = beatCloser
	beatLabel = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.72, 0.3),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 245, 210),
		ZIndex = 3,
		Parent = beatRing,
	})
	Ui.outline(beatLabel, 3)
	-- Crans du soulevé, sous l'anneau
	local pips = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 12),
		Size = UDim2.fromScale(0.6, 0.14),
		BackgroundTransparency = 1,
		Parent = beatRing,
	}, {
		Ui.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0.08, 0),
		}),
	})
	for index = 1, PumpGod.Finale.Lift.Steps do
		local pip = Ui.create("Frame", {
			Name = "Pip" .. index,
			LayoutOrder = index,
			Size = UDim2.fromScale(0.22, 1),
			BackgroundColor3 = Color3.fromRGB(70, 60, 80),
			Parent = pips,
		}, {
			Ui.create("UIAspectRatioConstraint", { AspectRatio = 1 }),
			Ui.corner(UDim.new(0.5, 0)),
			Ui.stroke(Ui.Ink, 3, 0),
		})
		table.insert(beatPips, pip)
	end

	gui.Parent = player:WaitForChild("PlayerGui")
end

local function showControls(visible: boolean)
	hud.Visible = visible
	bossBar.Visible = visible
	rollButton.Visible = visible and not (fight and fight.finale)
	flexButton.Visible = visible
	if not visible and flexHeld then
		flexHeld = nil
	end
	if not visible then
		SprintController.SetHidden(false)
	end
end

-- ------------------------------------------------------------------ messages du serveur
local function clearField(current: Fight)
	for _, zone in current.zones do
		zone.Destroy()
	end
	table.clear(current.zones)
	for _, thing in current.things do
		thing:Destroy()
	end
	table.clear(current.things)
	for _, effect in current.effects do
		effect:Destroy()
	end
	table.clear(current.effects)
	for _, shot in current.javelins do
		shot.fx:Destroy()
	end
	table.clear(current.javelins)
	for _, disc in current.discs do
		disc:Destroy()
	end
	table.clear(current.discs)
	table.clear(current.discAt)
	if current.sacred then
		current.sacred.fx:Destroy()
		current.sacred = nil
	end
	if current.amphora then
		current.amphora.fx:Destroy()
		current.amphora = nil
	end
	current.carrying = nil
	current.windedUntil = 0
end

local function clear()
	local current = fight
	if not current then
		return
	end
	clearField(current)
	if current.god then
		current.god:Destroy()
	end
	if current.chantFx then
		current.chantFx:Destroy()
	end
	Fighter.Release(current.fighter)
	fight = nil
	showControls(false)
	beatRing.Visible = false
	cheerButton.Visible = false
	if punch and workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = punch.base
		punch = nil
	end
	if SoundController then
		SoundController.SetArena(false)
	end
	if os.clock() > cinematicUntil then
		releaseCamera()
	end
end

local function findGod(message)
	local model = message.boss
	if typeof(model) ~= "Instance" then
		model = workspace:WaitForChild("ColosseumPumpGod", 5)
	end
	local current = fight
	if current and model and model:IsA("Model") and model.PrimaryPart and fight == current then
		current.god = God.new(model, message.bossAt)
	end
end

-- Le combattant frappe le dieu : le champ de vision se resserre d'un coup puis revient (sensation d'impact). Calculé
-- à chaque image (stepPunchCamera) plutôt qu'avec un Tween : toujours rendu à sa valeur, même si l'image se fige.
local function punchCamera(power: boolean)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cam = PumpGod.HitCam
	local base = if punch then punch.base else camera.FieldOfView
	punch = { at = os.clock(), amount = if power then cam.PowerFov else cam.Fov, base = base }
end

local function stepPunchCamera()
	local current = punch
	local camera = workspace.CurrentCamera
	if not current or not camera then
		return
	end
	local k = (os.clock() - current.at) / PumpGod.HitCam.Time
	if k >= 1 then
		camera.FieldOfView = current.base
		punch = nil
		return
	end
	-- Resserré d'un coup, puis il revient en dépassant à peine (ressort)
	camera.FieldOfView = current.base - current.amount * math.exp(-k * 4) * math.cos(k * 5)
end

local handlers = {}

function handlers.Start(message)
	clear()
	fight = {
		fighter = message.player,
		center = message.center,
		maxHp = message.maxHp,
		hp = message.hp,
		god = nil,
		ended = false,
		zones = {},
		things = {},
		effects = {},
		javelins = {},
		discs = {},
		discAt = {},
		carrying = nil,
		sacred = nil,
		windedUntil = 0,
		beatFrom = 0,
		beatTo = 0,
		tips = {},
		round = 1,
		finale = nil,
		chantFx = nil,
		amphora = nil,
		chant = false,
		crowd = 0,
		crowdStep = PumpGod.Crowd.Step,
		cheersLeft = PumpGod.Crowd.Max,
	}
	task.spawn(findGod, message)
	if SoundController and (mine() or near(message.center)) then
		SoundController.SetArena(true)
	end
	if mine() then
		showControls(true)
		rollReadyAt = 0
		setHp(message.hp, message.maxHp)
		bossFill.Size = UDim2.fromScale(1, 1)
		-- Caméra derrière lui, tournée vers la piste et le dieu (le serveur l'a téléporté face au centre)
		task.delay(0.15, function()
			local root = rootOf(player)
			local camera = workspace.CurrentCamera
			if root and camera then
				local ahead = (message.center - root.Position) * Vector3.new(1, 0, 1)
				ahead = if ahead.Magnitude > 1 then ahead.Unit else root.CFrame.LookVector
				local eye = root.Position - ahead * 9 + Vector3.new(0, 5, 0)
				camera.CFrame = CFrame.lookAt(eye, root.Position + ahead * 12)
			end
		end)
		if typeof(message.ascension) == "number" then
			-- D139 : revanche d'Ascension, sa nouvelle règle d'abord
			local level = message.ascension
			showBanner(
				Texts.Get("Ascension.FightIntro", { level = level, rule = Texts.Get(`Ascension.Rule.{level}`) }),
				4.5
			)
		else
			showBanner(Texts.Get("PumpGod.Intro"), 3.5)
		end
	elseif near(message.center) then
		local text = if typeof(message.ascension) == "number"
			then Texts.Get("Ascension.Watching", { name = message.player.DisplayName, level = message.ascension })
			else Texts.Get("PumpGod.Watching", { name = message.player.DisplayName })
		showBanner(text, 3)
	end
end

function handlers.Move(message)
	local current = fight
	if current and current.god then
		current.god:MoveTo(message.from, message.to, message.start, message.arrive)
		if near(current.center) and (message.to - message.from).Magnitude > 4 then
			local dust = Color3.fromRGB(225, 200, 160)
			Fx.GroundBurst(message.from, 3, 9, dust, 0.45)
			task.delay(math.max(message.arrive - Zones.ServerNow(), 0), function()
				if fight == current and not current.ended then
					Fx.GroundBurst(message.to, 3, 11, dust, 0.5)
				end
			end)
		end
	end
end

local function removeZone(current: Fight, id: number, at: number)
	task.delay(math.max(at - Zones.ServerNow(), 0) + 0.1, function()
		local zone = current.zones[id]
		if zone then
			current.zones[id] = nil
			zone.Destroy()
		end
	end)
end

local function atImpact(current: Fight, impact: number, callback: () -> ())
	task.delay(math.max(impact - Zones.ServerNow(), 0), function()
		if fight == current and not current.ended then
			callback()
		end
	end)
end

-- Son à l'impact de chaque attaque : { nom, hauteur }
local IMPACT_SOUNDS = {
	Bolt = { "PumpGodBolt", 1 },
	Wave = { "PumpGodSlam", 0.7 },
	Slam = { "PumpGodSlam", 1 },
	Javelin = { "PumpGodWhoosh", 1.2 },
	Column = { "PumpGodSlam", 0.8 },
	Tiles = { "PumpGodSlam", 1.25 },
	Dumbbell = { "PumpGodSlam", 0.9 },
	Chariot = { "PumpGodSlam", 0.75 },
	Leap = { "PumpGodSlam", 0.65 },
	Storm = { "PumpGodStorm", 1 },
	Gaze = { "PumpGodWhoosh", 0.6 },
}

function handlers.Attack(message)
	local current = fight
	if not current or current.ended then
		return
	end
	if current.god then
		current.god:Play(message.kind, message.start, message.impact)
	end
	if not near(current.center) then
		return
	end
	local id = message.id
	local kind = message.kind
	-- Petit signal à chaque nouvelle zone (pour le combattant : lisibilité, D89)
	if current.fighter == player then
		sfx("PumpGodWarn", if kind == "Storm" or kind == "Gaze" then 0.8 else 1)
	end
	local sound = IMPACT_SOUNDS[kind]
	if sound then
		sfxAt(message.impact, sound[1], sound[2])
	end
	if kind == "Leap" then
		sfx("PumpGodWhoosh", 0.8)
	end
	if kind == "Bolt" then
		current.zones[id] = Zones.Circle(message.at, message.radius, message.start, message.impact)
		removeZone(current, id, message.impact)
		atImpact(current, message.impact, function()
			Fx.Bolt(message.at, message.radius, if current.god then current.god:Hand("Right") else message.at)
			shakeIfNear(message.at, 30, 0.35)
		end)
	elseif kind == "Dumbbell" then
		current.zones[id] = Zones.Band(message.a, message.b, message.width, message.start, message.impact)
		removeZone(current, id, message.impact + (message.b - message.a).Magnitude / message.speed)
		table.insert(
			current.things,
			Fx.Dumbbell(message, function()
				return fight == current
			end, function()
				shakeIfNear(message.a, 40, 0.25)
			end)
		)
	elseif kind == "Wave" then
		current.zones[id] =
			Zones.Ring(message.at, message.start, message.impact, message.speed, message.thickness, message.maxRadius)
		removeZone(current, id, message.impact + message.maxRadius / message.speed)
		atImpact(current, message.impact, function()
			Fx.GroundBurst(message.at, 10, 26, GOLD)
			shakeIfNear(message.at, 80, 0.3)
		end)
	elseif kind == "Slam" then
		current.zones[id] =
			Zones.Cone(message.at, message.dir, message.angle, message.length, message.start, message.impact)
		removeZone(current, id, message.impact)
		atImpact(current, message.impact, function()
			local fist = message.at + message.dir * 5
			Fx.GroundBurst(fist, 6, message.length * 1.2, Color3.fromRGB(230, 200, 150), 0.6)
			Fx.GroundBurst(fist, 4, 14, GOLD, 0.35)
			shakeIfNear(message.at, 60, 0.45)
		end)
	elseif kind == "Javelin" then
		-- Bande fine jusqu'au mur ; le javelot dans sa main, puis lancé
		local b = message.at + message.dir * message.length
		current.zones[id] = Zones.Band(message.at, b, message.radius * 2, message.start, message.impact)
		removeZone(current, id, message.impact + message.length / message.speed)
		local god = current.god
		local fx = Fx.Javelin(message, function()
			return if god and god.model.Parent then god:Hand("Right") else message.at + Vector3.new(0, 10, 0)
		end)
		current.javelins[id] = {
			fx = fx,
			at = message.at,
			dir = message.dir,
			speed = message.speed,
			impact = message.impact,
			flying = true,
		}
		task.delay(math.max(message.impact + message.length / message.speed - Zones.ServerNow(), 0) + 0.3, function()
			current.javelins[id] = nil
		end)
		tip("Javelin")
	elseif kind == "Column" then
		current.zones[id] = Zones.Band(message.a, message.b, message.width, message.start, message.impact)
		removeZone(current, id, message.impact)
		local column = Fx.Column(message.a, message.b, message.width, message.start, message.impact, function()
			return fight == current and not current.ended
		end)
		table.insert(current.effects, column)
		atImpact(current, message.impact, function()
			shakeIfNear((message.a + message.b) / 2, 40, 0.35)
		end)
	elseif kind == "Tiles" then
		current.zones[id] = Zones.Tiles(message.cells, message.cell, message.start, message.impact)
		removeZone(current, id, message.impact)
		atImpact(current, message.impact, function()
			Fx.TileBurst(message.cells, message.cell)
			shakeIfNear(current.center, 80, 0.25)
		end)
		tip("Tiles")
	elseif kind == "Chariot" then
		current.zones[id] = Zones.Band(message.a, message.b, message.width, message.start, message.impact)
		removeZone(current, id, message.impact + (message.b - message.a).Magnitude / message.speed)
		table.insert(
			current.things,
			Fx.Chariot(message, function()
				return fight == current
			end, function()
				shakeIfNear(message.a, 40, 0.3)
			end)
		)
	elseif kind == "Leap" then
		local fighter = current.fighter
		current.zones[id] = Zones.Chase(function()
			local root = rootOf(fighter)
			return if root then Vector3.new(root.Position.X, message.at.Y, root.Position.Z) else nil
		end, message.radius, message.start, message.impact)
		removeZone(current, id, message.impact)
		if current.god then
			current.god:Leap(message.start, message.rise, message.lock, message.impact)
		end
		atImpact(current, message.impact, function()
			local god = current.god
			local at = if god then god:Ground(Zones.ServerNow()) else message.at
			Fx.GroundBurst(at, 6, message.radius * 3, Color3.fromRGB(230, 200, 150), 0.6)
			Fx.GroundBurst(at, 4, message.radius * 2, GOLD, 0.4)
			shakeIfNear(at, 90, 0.6)
		end)
		tip("Leap")
	elseif kind == "Storm" then
		current.zones[id] =
			Zones.Storm(message.at, message.radius, message.safes, message.safeRadius, message.start, message.impact)
		removeZone(current, id, message.impact)
		atImpact(current, message.impact, function()
			local hand = if current.god then current.god:Hand("Right") else message.at + Vector3.new(0, 30, 0)
			Fx.Storm(message.at, message.radius, message.safes, message.safeRadius, hand)
			shakeIfNear(current.center, 120, 0.45)
		end)
		tip("Storm")
	elseif kind == "Gaze" then
		current.zones[id] = Zones.Sweep(
			message.at,
			message.from,
			message.to,
			message.width,
			message.length,
			message.start,
			message.impact,
			message.ends
		)
		removeZone(current, id, message.ends)
		local god = current.god
		table.insert(
			current.effects,
			Fx.Gaze(function()
				return if god and god.model.Parent then god:Eyes() else message.at + Vector3.new(0, 25, 0)
			end, message.at, message.from, message.to, message.length, message.impact, message.ends)
		)
		tip("Gaze")
	end
end

function handlers.LeapLock(message)
	local current = fight
	if not current or current.ended then
		return
	end
	local zone = current.zones[message.id]
	if zone and zone.Lock then
		zone.Lock(message.at)
	end
	local god = current.god
	if god then
		god:MoveTo(god:Ground(message.lock), message.at, message.lock, message.impact)
	end
end

-- Nouvelle manche : le terrain se vide, titre, vie rendue ; le dieu se replace (ou revient en géant)
function handlers.Round(message)
	local current = fight
	if not current or current.ended then
		return
	end
	clearField(current)
	current.round = message.round
	current.hp = message.hp
	local god = current.god
	if typeof(message.boss) == "Instance" and (not god or god.model ~= message.boss) then
		if god then
			god:Destroy()
			current.god = nil
		end
		task.spawn(findGod, message)
	elseif god then
		god:MoveTo(god:Ground(message.start), message.bossAt, message.start, message.start + 1.2)
	end
	if near(current.center) then
		showBanner(Texts.Get(message.title), 3.5)
		shakeIfNear(current.center, 200, 0.3)
	end
	sfx("PumpGodCrowd")
	if current.fighter == player then
		setHp(message.hp, message.maxHp)
		setBar(bossFill, 1)
	end
end

-- Finale (D110) : le dieu, à taille normale, tombe à genoux devant le combattant ; le combattant le soulève
-- Hauteur affichée du dieu selon l'étape du suplex (0 à genoux, Hug agrippé, 1 au-dessus de la tête)
local function suplexHeight(phase: string, step: number, steps: number): number
	local hug = PumpGod.Finale.Hug
	if phase == "Lift" then
		return hug + (1 - hug) * step / math.max(steps, 1)
	elseif phase == "Aim" or phase == "Throw" then
		return 1
	elseif phase == "Fall" then
		return hug
	end
	return 0
end

function handlers.Finale(message)
	local current = fight
	if not current or current.ended then
		return
	end
	clearField(current)
	if current.god then
		current.god:Destroy()
		current.god = nil
	end
	findGod(message)
	local finale = {
		beatStart = message.beatStart,
		base = message.base,
		phase = "Intro",
		step = 0,
		steps = PumpGod.Finale.Lift.Steps,
		beatAt = math.huge,
		lead = 1,
		beatWindow = 0,
		aimStart = 0,
		aimEnds = 0,
		period = 1,
		window = 0,
		pose = {
			phase = "Intro",
			k = 0,
			heaveAt = -math.huge,
			missAt = -math.huge,
			throwAt = -math.huge,
			shoveAt = -math.huge,
		},
		shot = 0,
		cut = true,
		ring = nil,
	}
	current.finale = finale
	local fighter = current.fighter
	if fighter == player then
		SprintController.SetHidden(true) -- plus de déplacement : COURIR ne servait à rien, à côté du bouton à marteler
	end
	if fighter == player or near(current.center) then
		Fighter.Release(fighter)
		Fighter.Finale(fighter, function()
			return finale.pose
		end)
	end
	local god = current.god
	if god then
		god:Suplex(0, function()
			return Fighter.Hands(fighter)
		end)
	end
	if near(current.center) then
		showBanner(Texts.Get("PumpGod.Finale"), 2.5)
	end
	sfx("PumpGodCrowd")
	if current.fighter == player then
		rollButton.Visible = false
		bossFill.Size = UDim2.fromScale(0, 1)
	end
end

-- Éclat de l'anneau jugé, et retour du combattant (or : réussi ; rouge : raté)
local function ringResult(finale, good: boolean)
	finale.ring = { at = os.clock(), good = good }
end

-- Étapes du suplex (le serveur juge chaque anneau) : agrippé, poussée réussie ou ratée, au-dessus de la tête,
-- lancer raté (il retombe), lancé
function handlers.Suplex(message)
	local current = fight
	local finale = current and current.finale
	if not current or not finale then
		return
	end
	local previous = finale.phase
	finale.phase = message.phase
	finale.step, finale.steps = message.step, message.steps
	finale.beatAt, finale.lead, finale.beatWindow = message.beatAt, message.lead, message.beatWindow
	finale.aimStart, finale.aimEnds = message.aimStart, message.aimEnds
	finale.period, finale.window = message.period, message.window
	local pose = finale.pose
	pose.phase = message.phase
	local god = current.god
	if god then
		god:SetLift(suplexHeight(message.phase, message.step, message.steps))
	end
	local mineNow = current.fighter == player
	local seen = mineNow or near(current.center)
	local root = rootOf(current.fighter)
	local result = message.result
	local clock = os.clock()
	if previous == "Intro" and message.phase == "Grip" and mineNow then
		-- Plan coupé : en glissant, la caméra traversait le corps du dieu
		finale.cut = true
		showBanner(Texts.Get("PumpGod.SuplexGrip"), 2.5)
		tip("Finale")
	end
	if result == "Grab" then
		-- Agrippé : il l'arrache du sol et le colle contre lui
		ringResult(finale, true)
		pose.heaveAt = clock
		sfx("RepPerfect")
		sfx("PumpGodSlam", 1.2)
		if seen and god then
			Fx.Impact(god:Chest(), 1.5)
		end
		if mineNow then
			showBanner(Texts.Get("PumpGod.SuplexLocked"), 1.4)
			shake(0.25, 0.2)
			punchCamera(true)
			finale.shot += 1
			finale.cut = true
		end
	elseif result == "Heave" then
		-- Poussée réussie : les jambes poussent, la piste se fend, la foudre tombe autour d'eux au dernier cran
		ringResult(finale, true)
		pose.heaveAt = clock
		local last = message.step >= message.steps
		sfx("RepPerfect", 1 + message.step * 0.08)
		sfx("PumpGodSlam", 0.9 + message.step * 0.1)
		if seen and root then
			local feet = root.Position - Vector3.new(0, 2.5, 0)
			Fx.GroundBurst(feet, 2, 9 + message.step * 3, GOLD, 0.45)
			if last then
				for index = 1, 3 do
					local angle = index / 3 * math.pi * 2
					local at = feet + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 9
					Fx.Bolt(at, 2.5, at + Vector3.new(0, 80, 0))
				end
				sfx("PumpGodBolt")
				sfx("PumpGodCrowd")
			end
			Fx.Float(
				root.Position + Vector3.new(0, 7, 0),
				Texts.Get("PumpGod.SuplexStep", { step = message.step, steps = message.steps }),
				GOLD,
				if last then 170 else 130
			)
		end
		if mineNow then
			shake(if last then 0.45 else 0.25, if last then 0.35 else 0.2)
			punchCamera(true)
			finale.shot += 1
			finale.cut = true
			for index, pip in beatPips do
				pip.BackgroundColor3 = if index <= message.step then GOLD else Color3.fromRGB(70, 60, 80)
			end
			if message.phase == "Aim" then
				showBanner(Texts.Get("PumpGod.SuplexAim"), 1.5)
				sfx("PumpGodWarn")
			end
		end
	elseif result == "Early" or result == "Late" then
		-- Anneau raté : repoussé (pour agripper) ou il glisse d'un cran (pendant le soulevé)
		ringResult(finale, false)
		if message.phase == "Grip" then
			pose.shoveAt = clock
		end
		sfx("PumpGodSlam", 0.75)
		if seen and god then
			Fx.Impact(god:Chest(), 1)
		end
		if mineNow then
			local what = if message.phase == "Grip" then "Shove" else "Slip"
			showBanner(Texts.Get(`PumpGod.Suplex{result}{what}`), 1.4)
			for index, pip in beatPips do
				pip.BackgroundColor3 = if index <= message.step then GOLD else Color3.fromRGB(70, 60, 80)
			end
		end
	elseif result == "Drop" then
		-- Lancer raté : il lui retombe dessus
		pose.missAt = clock
		if seen and god then
			Fx.Impact(god:Chest(), 2)
			if root then
				Fx.GroundBurst(root.Position - Vector3.new(0, 2.5, 0), 2, 12, Color3.fromRGB(255, 120, 80), 0.5)
			end
		end
		sfx("PumpGodBolt")
		sfx("PumpGodSlam")
		if mineNow then
			showBanner(Texts.Get("PumpGod.SuplexMiss"), 1.6)
			shake(0.5, 0.35)
			finale.shot += 1
			finale.cut = true
			for _, pip in beatPips do
				pip.BackgroundColor3 = Color3.fromRGB(70, 60, 80)
			end
		end
	elseif result == "Throw" then
		-- Lancé : explosion dorée, foudre, il tournoie jusqu'au ciel
		pose.throwAt = clock
		if god then
			god:Eject()
		end
		if seen and root then
			local feet = root.Position - Vector3.new(0, 2.5, 0)
			Fx.GroundBurst(feet, 3, 26, GOLD, 0.8)
			Fx.Impact(root.Position + Vector3.new(0, 6, 0), 3)
			for index = 1, 5 do
				local angle = index / 5 * math.pi * 2
				local at = feet + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 14
				Fx.Bolt(at, 3, at + Vector3.new(0, 90, 0))
			end
		end
		sfx("PumpGodBolt")
		sfx("PumpGodCrowd")
		if mineNow then
			showBanner(Texts.Get("PumpGod.SuplexThrown"), 2.2)
			shake(0.6, 0.5)
			punchCamera(true)
			finale.shot += 1
			finale.cut = true
		end
	end
end

-- ------------------------------------------------------------------ foule
local function crowdBanner(key: string)
	local current = fight
	if current and near(current.center) then
		showBanner(Texts.Get(key), 2.5)
	end
	sfx("PumpGodCrowd")
end

function handlers.Crowd(message)
	local current = fight
	if not current or current.fighter == player then
		return
	end
	current.crowd = message.gauge
	current.crowdStep = message.step
	current.cheersLeft = message.left
	setBar(cheerFill, math.clamp(message.gauge / math.max(message.step, 1), 0, 1))
	cheerLeft.Text = Texts.Get("PumpGod.CheerLeft", { left = message.left })
end

function handlers.Amphora(message)
	local current = fight
	if not current or current.ended then
		return
	end
	if current.amphora then
		current.amphora.fx:Destroy()
	end
	current.amphora = {
		id = message.id,
		fx = if near(current.center) then Fx.Amphora(message.at) else { Destroy = function() end },
	}
	crowdBanner("PumpGod.Crowd.Amphora")
end

function handlers.AmphoraGone(message)
	local current = fight
	if current and current.amphora and current.amphora.id == message.id then
		current.amphora.fx:Destroy()
		current.amphora = nil
	end
end

function handlers.Heal(message)
	local current = fight
	if not current or current.ended then
		return
	end
	handlers.AmphoraGone(message)
	current.hp = message.hp
	if not current.finale and (message.player == player or near(current.center)) then
		Fighter.Play(message.player, "Hit")
	end
	local root = rootOf(message.player)
	if root and near(current.center) then
		Fx.GroundBurst(root.Position - Vector3.new(0, 2.8, 0), 3, 12, Color3.fromRGB(255, 140, 200), 0.5)
		Fx.Float(
			root.Position + Vector3.new(0, 4, 0),
			Texts.Get("PumpGod.Heal", { hp = message.amount }),
			Color3.fromRGB(110, 230, 110),
			110
		)
	end
	if current.fighter == player then
		setHp(message.hp, current.maxHp)
	end
	sfx("RepPerfect", 1.3)
end

function handlers.Petals(message)
	local current = fight
	local god = current and current.god
	if not current or current.ended then
		return
	end
	if god and near(current.center) then
		Fx.Petals(function()
			return god:Top()
		end, message.ends)
	end
	crowdBanner("PumpGod.Crowd.Petals")
end

function handlers.Chant()
	local current = fight
	if not current or current.ended then
		return
	end
	current.chant = true
	if not current.chantFx and near(current.center) then
		local fighter = current.fighter
		current.chantFx = Fx.Chant(function()
			return rootOf(fighter)
		end)
	end
	crowdBanner("PumpGod.Crowd.Chant")
end

function handlers.ChantUsed()
	local current = fight
	if not current then
		return
	end
	current.chant = false
	if current.chantFx then
		current.chantFx:Destroy()
		current.chantFx = nil
	end
end

function handlers.Hit(message)
	local current = fight
	if not current or current.ended then
		return
	end
	current.hp = message.hp
	local root = rootOf(message.player)
	if root and near(current.center) then
		Fx.Float(
			root.Position + Vector3.new(0, 4, 0),
			Texts.Get("PumpGod.Damage", { damage = message.damage }),
			RED,
			90
		)
	end
	if mine() then
		setHp(message.hp, current.maxHp)
		hurt()
		sfx("PumpGodHurt")
	end
end

function handlers.BossHit(message)
	local current = fight
	if not current then
		return
	end
	if current.fighter == player then
		setBar(bossFill, math.clamp(message.hp / math.max(message.maxHp, 1), 0, 1))
	end
	local power = message.kind == "PowerPunch" or message.kind == "Beam"
	sfx("PumpGodPunch", if power then 0.75 else 1 + math.random() * 0.15)
	if current.fighter == player then
		punchCamera(power)
	end
	local god = current.god
	if god then
		god:Hurt(if power then 1.5 else 1)
		if near(current.center) then
			local chest = god:Chest()
			Fx.Impact(chest, if message.kind == "PowerPunch" or message.kind == "Beam" then 2 else 1)
			Fx.Float(chest + Vector3.new(0, 3, 0), Texts.Get("PumpGod.Damage", { damage = message.damage }), GOLD)
		end
	end
end

function handlers.Winded(message)
	local current = fight
	if not current or current.ended then
		return
	end
	current.windedUntil = message.ends
	local god = current.god
	if god then
		god:Winded(message.start, message.ends)
		if near(current.center) then
			table.insert(
				current.effects,
				Fx.Stars(function()
					return god:Top()
				end, message.ends)
			)
		end
	end
	tip("Winded")
end

function handlers.Punch(message)
	local current = fight
	if not current or current.ended then
		return
	end
	local root = rootOf(message.player)
	if message.player == player or near(current.center) then
		Fighter.Play(message.player, if message.power then "Power" else "Jab")
		if current.god then
			Fighter.Face(message.player, current.god:Chest())
		end
	end
	if message.player.Character and near(current.center) then
		-- Petit élan vers l'avant du personnage (local)
		local god = current.god
		if root and god then
			local chest = god:Chest()
			Fx.Impact(root.Position:Lerp(chest, 0.5), 0.6)
		end
	end
	if message.power then
		if current.god and near(current.center) then
			Fx.Float(current.god:Chest() + Vector3.new(0, 6, 0), Texts.Get("PumpGod.PowerPunch"), GOLD, 170)
		end
		shakeIfNear(current.center, 200, 0.4)
	end
	if current.fighter == player then
		if message.combo == 2 then
			-- Le 3e coup en rythme : le bouton brille pendant la bonne fenêtre
			current.beatFrom = os.clock() + PumpGod.Punch.BeatFrom
			current.beatTo = os.clock() + PumpGod.Punch.BeatTo
			tip("Beat")
		else
			current.beatFrom, current.beatTo = 0, 0
		end
	end
end

function handlers.Parry(message)
	local current = fight
	if not current then
		return
	end
	local shot = current.javelins[message.id]
	if shot then
		shot.flying = false
		shot.fx:Reverse(message.from, function()
			return godChest(current, message.to)
		end, message.start, message.arrive)
	end
	local zone = current.zones[message.id]
	if zone then
		current.zones[message.id] = nil
		zone.Destroy()
	end
	if near(current.center) then
		Fx.Impact(message.from + Vector3.new(0, 3, 0), 1)
	end
	if current.fighter == player or near(current.center) then
		Fighter.Play(current.fighter, "Parry")
		Fighter.Face(current.fighter, message.from)
	end
	if current.fighter == player then
		shake(0.2, 0.15)
	end
	sfx("PumpGodPunch", 1.35)
end

function handlers.Disc(message)
	local current = fight
	if not current or current.ended then
		return
	end
	current.discAt[message.id] = message.at
	if near(current.center) then
		current.discs[message.id] = Fx.Disc(message.at)
		Fx.GroundBurst(message.at, 2, 8, GOLD, 0.4)
	end
	tip("Disc")
end

function handlers.DiscGone(message)
	local current = fight
	if not current then
		return
	end
	current.discAt[message.id] = nil
	local disc = current.discs[message.id]
	if disc then
		current.discs[message.id] = nil
		disc:Destroy()
	end
end

function handlers.DiscPick(message)
	local current = fight
	if not current then
		return
	end
	current.discAt[message.id] = nil
	if current.fighter == player then
		current.carrying = message.id
		sfx("RepGood")
	end
	if message.player == player or near(current.center) then
		Fighter.Play(message.player, "Pick")
		Fighter.Hold(message.player, "Carry")
	end
	local disc = current.discs[message.id]
	if disc then
		-- Dans ses mains au-dessus de la tête (ou au-dessus de lui s'il n'est pas animé)
		disc:Carry(function()
			local root = rootOf(message.player)
			if not root then
				return nil
			end
			local look = root.CFrame.LookVector
			local yaw = math.atan2(-look.X, -look.Z)
			local hands = Fighter.Hands(message.player)
			local high = root.Position.Y + 2.5
			if hands and hands.Y > high then
				return { point = hands, yaw = yaw }
			end
			return { point = root.Position + Vector3.new(0, 3, 0), yaw = yaw }
		end)
	end
end

function handlers.DiscThrow(message)
	local current = fight
	if not current then
		return
	end
	if current.fighter == player then
		current.carrying = nil
	end
	Fighter.Hold(message.player, nil)
	if message.player == player or near(current.center) then
		Fighter.Play(message.player, "Throw")
		Fighter.Face(message.player, godChest(current, message.to))
	end
	local disc = current.discs[message.id]
	if disc then
		current.discs[message.id] = nil
		disc:Throw(message.from, function()
			return godChest(current, message.to)
		end, message.start, message.arrive, function() end)
	end
end

function handlers.Sacred(message)
	local current = fight
	if not current or current.ended then
		return
	end
	if current.sacred then
		current.sacred.fx:Destroy()
	end
	current.sacred = {
		id = message.id,
		at = message.at,
		radius = message.radius,
		fx = if near(current.center) then Fx.Sacred(message.at, message.radius) else { Destroy = function() end },
	}
	tip("Sacred")
end

function handlers.SacredGone(message)
	local current = fight
	if current and current.sacred and current.sacred.id == message.id then
		current.sacred.fx:Destroy()
		current.sacred = nil
	end
end

function handlers.Charge(message)
	local current = fight
	if current and (current.fighter == player or near(current.center)) then
		Fighter.Hold(current.fighter, if message.cancel then nil else "Charge")
	end
	local sacred = current and current.sacred
	if sacred and sacred.fx.SetCharge then
		if message.cancel then
			sacred.fx:SetCharge(nil, nil)
		else
			sacred.fx:SetCharge(message.start, message.ends)
		end
	end
end

function handlers.Beam(message)
	local current = fight
	if not current then
		return
	end
	if current.sacred and current.sacred.id == message.id then
		current.sacred.fx:Destroy()
		current.sacred = nil
	end
	Fighter.Hold(current.fighter, nil)
	if current.fighter == player or near(current.center) then
		Fighter.Play(current.fighter, "Beam")
		Fighter.Face(current.fighter, godChest(current, message.to))
	end
	if near(current.center) then
		Fx.Beam(message.from + Vector3.new(0, 2, 0), godChest(current, message.to))
	end
	shakeIfNear(current.center, 200, 0.35)
end

function handlers.Roll(message)
	-- Pour les autres : la roulade du combattant (sa position arrive déjà par le serveur)
	if message.player ~= player and fight and near(fight.center) and message.player.Character then
		rollSpin(message.player.Character)
		Fighter.Play(message.player, "Roll")
	end
end

function handlers.End(message)
	local current = fight
	if not current then
		return
	end
	local wasMine = current.fighter == player
	current.ended = true
	clearField(current)
	showControls(false)
	beatRing.Visible = false
	local fighter = current.fighter
	task.delay(if message.reason == "Victory" then 1.5 else 0, function()
		Fighter.Release(fighter)
	end)
	local god = current.god
	if god then
		god:SetHittable(false)
	end
	if message.reason == "Victory" then
		if god and god.rig and near(current.center) then
			-- Il devient une constellation qui pose (double biceps) au-dessus du Colisée
			god:Clash(false)
			god:Taunt()
			god:Step(Zones.ServerNow(), nil)
			local points = god:Skeleton()
			god.taunting = false
			local pivot = god.model:GetPivot().Position
			local sky = current.center + Vector3.new(0, 110, 0)
			local scale = 60 / math.max(god.height, 1)
			for name, at in points do
				points[name] = sky + (at - pivot) * scale
			end
			task.delay(2.2, function()
				Fx.Constellation(points, God.Links, 14)
			end)
		end
		if god then
			god:Clash(false)
			god:Eject()
			if near(current.center) then
				Fx.Impact(god:Chest(), 3)
			end
		end
		sfx("BossVictory")
		sfx("PumpGodCrowd")
		if wasMine then
			showBanner(Texts.Get("PumpGod.Victory"), 5)
			-- La caméra suit le dieu vers le ciel, où il devient une constellation
			cinematicUntil = os.clock() + PumpGod.Camera.VictoryLook
			local camera = workspace.CurrentCamera
			local root = rootOf(player)
			if camera and root then
				local sky = current.center + Vector3.new(0, 110, 0)
				local from = root.Position + Vector3.new(0, 4, 0) - flat(sky - root.Position).Unit * 14
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = CFrame.lookAt(from, current.center + Vector3.new(0, 20, 0))
				TweenService:Create(camera, TweenInfo.new(2.5, Enum.EasingStyle.Sine), {
					CFrame = CFrame.lookAt(from, sky),
				}):Play()
				-- (pas de comparaison d'horloge : le délai peut finir une fraction avant cinematicUntil)
				local mineUntil = cinematicUntil
				task.delay(PumpGod.Camera.VictoryLook, function()
					if cinematicUntil == mineUntil then
						releaseCamera()
					end
				end)
			end
			local reward = message.reward or {}
			local lines = {}
			local ascension = if typeof(reward.ascension) == "table" then reward.ascension else nil
			if reward.firstWin then
				table.insert(lines, Texts.Get("Boss.NewStage", { stage = Texts.Get(`Stage.{reward.stageId}`) }))
				table.insert(lines, Texts.Get("Boss.RewardCash", { cash = reward.cash }))
			end
			if ascension then
				-- D139 : cran d'Ascension franchi
				local level = ascension.level
				table.insert(lines, Texts.Get("Boss.RewardCash", { cash = Format.Short(ascension.cash) }))
				table.insert(
					lines,
					Texts.Get("Ascension.VictoryTitle", { title = Texts.Get(`Nick.Title.{ascension.title}`) })
				)
				table.insert(lines, Texts.Get("Ascension.RewardAura"))
				table.insert(lines, Texts.Get("Ascension.RewardBody", { percent = ascension.body }))
				local nextLevel = Ascension.Levels[level + 1]
				table.insert(
					lines,
					if nextLevel
						then Texts.Get("Ascension.RewardNext", { level = level + 1, mog = Format.Short(nextLevel.Mog) })
						else Texts.Get("Ascension.RewardMax")
				)
			else
				table.insert(lines, Texts.Get("PumpGod.RewardName"))
				table.insert(lines, Texts.Get("PumpGod.RewardLaurel"))
				table.insert(lines, Texts.Get("PumpGod.RewardStatue"))
			end
			local function showCard()
				rewardTitle.Text = if ascension
					then Texts.Get("Ascension.PanelTitle", { level = ascension.level })
					else Texts.Get("PumpGod.RewardTitle")
				rewardLines.Text = table.concat(lines, "\n")
				rewardCard.Visible = true
				task.delay(8, function()
					rewardCard.Visible = false
				end)
			end
			task.delay(PumpGod.Camera.VictoryLook - 0.5, function()
				if not ascension then
					showCard()
					return
				end
				-- Grande cérémonie de l'Ascension (rayons de la couleur du cran), puis la carte des récompenses
				local spec = Ascension.Levels[ascension.level] or Ascension.Levels[1]
				ShopArt.Celebrate({
					color = spec.Color,
					icon = Texts.Get("Ascension.Icon"),
					title = Texts.Get("Ascension.Victory", { level = ascension.level }),
					subtitle = Texts.Get(
						"Ascension.VictoryTitle",
						{ title = Texts.Get(`Nick.Title.{ascension.title}`) }
					),
					glyphs = { "★", "⭐", "💪", "✨" },
					duration = 3.6,
					onDone = showCard,
				})
			end)
		elseif near(current.center) then
			local ascension = message.reward and message.reward.ascension
			local text = if typeof(ascension) == "table"
				then Texts.Get("Ascension.VictoryWatch", { name = message.player.DisplayName, level = ascension.level })
				else Texts.Get("PumpGod.VictoryWatch", { name = message.player.DisplayName })
			showBanner(text, 4)
		end
	elseif message.reason == "Defeat" then
		if god then
			god:Taunt()
		end
		sfx("BossDefeat")
		if wasMine then
			releaseCamera()
		end
		if wasMine then
			local text = if (message.mogLost or 0) > 0
				then Texts.Get("PumpGod.DefeatMog", { mog = Format.Short(message.mogLost) })
				else Texts.Get("PumpGod.Defeat")
			showBanner(text, 5)
		end
	elseif wasMine then
		showBanner(Texts.Get("PumpGod.Stopped"), 3)
		releaseCamera()
	end
	-- Le dieu reste animé jusqu'à ce que le serveur le retire
	task.delay(PumpGod.EndDelay + 0.5, function()
		if fight == current then
			clear()
		end
	end)
end

function PumpGodController.Init(controllers)
	SoundController = controllers.SoundController
	SprintController = controllers.SprintController
	Fighter.Init(controllers.ActivityController)
end

function PumpGodController.Start()
	buildGui()
	Remotes.PumpGodUpdate.OnClientEvent:Connect(function(message)
		if typeof(message) ~= "table" then
			return
		end
		local handler = handlers[message.state]
		if handler then
			handler(message)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if fight and fight.finale and table.find(THROW_KEYS, input.KeyCode) then
			throw()
		elseif table.find(ROLL_KEYS, input.KeyCode) then
			roll()
		elseif table.find(FLEX_KEYS, input.KeyCode) and not flexHeld then
			if mine() then
				flexHeld = input
				flex(true)
			elseif fight and cheerButton.Visible then
				cheer()
			end
		end
	end)
	-- Finale, téléphone : glisser le doigt vers le haut (hors boutons) lance le dieu, une fois par geste
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.Touch and not processed then
			swipe = { input = input, y = input.Position.Y, done = false }
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local current = swipe
		if not current or current.input ~= input or current.done or not (fight and fight.finale) then
			return
		end
		if current.y - input.Position.Y >= PumpGod.Finale.Swipe then
			current.done = true
			throw()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if swipe and swipe.input == input then
			swipe = nil
		end
	end)
	-- Le dieu s'anime avant la physique (écriture des os, D86) ; puis les boutons
	RunService.PreSimulation:Connect(function()
		stepPunchCamera()
		local current = fight
		-- Le combattant d'abord : le dieu se pose ensuite dans ses mains (finale)
		local held = current and current.finale and current.god and current.god.suplex
		if held and current and current.finale then
			current.finale.pose.k = held.shown
		end
		Fighter.Step()
		if not current then
			return
		end
		local god = current.god
		if god then
			if not god.model.Parent then
				current.god = nil
			else
				local root = rootOf(current.fighter)
				god:Step(Zones.ServerNow(), if root then root.Position else nil)
			end
		end
		-- Finale (D138) : caméra en plans successifs (Config PumpGod.Camera) ; à chaque poussée réussie, elle change
		-- d'angle d'un coup (cut) ; l'anneau se referme au-dessus du dieu ; au-dessus de la tête, la barre du dieu
		-- devient la jauge de lancer (dorée au sommet : c'est le moment)
		local finale = current.finale
		if finale and current.fighter == player and not current.ended then
			local camera = workspace.CurrentCamera
			local base = finale.base
			local root = rootOf(player)
			local cam = PumpGod.Camera
			if base and camera and root then
				local up = Vector3.yAxis
				local fwd = flat(base.LookVector).Unit
				local right = flat(base.RightVector).Unit
				local chest = if god then god:Chest() else root.Position + fwd * 4 + up * 3
				local phase = finale.phase
				local eye, aim
				if phase == "Intro" then
					local mid = root.Position + fwd * PumpGod.Finale.Distance * 0.5
					local angle = math.rad(cam.SuplexAngle) + os.clock() * cam.IntroSpin
					local around = base:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, -math.cos(angle)))
					eye = mid + flat(around).Unit * cam.IntroDistance + up * cam.IntroHigh
					aim = mid + up * 2.5
				elseif phase == "Grip" then
					eye = root.Position - fwd * cam.ShoulderBack + right * cam.ShoulderSide + up * cam.ShoulderHigh
					aim = chest
				elseif phase == "Throw" then
					-- Il suit le dieu qui monte, depuis le bas, à côté du combattant
					eye = root.Position + right * cam.LowDistance * 0.6 - fwd * 3 + up * cam.LowHigh
					aim = chest:Lerp(root.Position + up * 3, 0.15)
				else
					local side = if finale.shot % 2 == 0 then 1 else -1
					local angle = math.rad(cam.SuplexAngle + (finale.shot % 3) * cam.ShotTurn) * side
					local around = base:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, -math.cos(angle)))
					if phase == "Aim" then
						eye = root.Position + flat(around).Unit * cam.LowDistance + up * cam.LowHigh
						aim = chest
					else
						eye = root.Position + flat(around).Unit * cam.SuplexDistance + up * cam.SuplexHigh
						aim = root.Position:Lerp(chest, 0.5)
					end
				end
				-- Téléphone debout : l'écran est étroit, la caméra recule (sinon le dieu le remplit entièrement) ; pas
				-- pendant l'intro, déjà large : elle passerait derrière le décor de l'arène
				if phase ~= "Intro" and Ui.isPhonePortrait() then
					eye = aim + (eye - aim) * cam.PortraitBack
				end
				local wanted = CFrame.lookAt(eye, aim)
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = if finale.cut then wanted else camera.CFrame:Lerp(wanted, cam.Follow)
				finale.cut = false
			end
			if finale.phase == "Aim" then
				local meter = aimMeter(finale, Zones.ServerNow())
				bossFill.Size = UDim2.fromScale(meter, 1)
				bossFill.BackgroundColor3 = if meter >= 1 - finale.window then GOLD else Color3.fromRGB(255, 255, 255)
			else
				bossFill.BackgroundColor3 = BOSS_COLOR
				bossFill.Size = UDim2.fromScale(suplexHeight(finale.phase, finale.step, finale.steps), 1)
			end
			-- Anneau : il apparaît lead secondes avant l'instant juste et se referme sur la cible ; jugé, il éclate
			local now = Zones.ServerNow()
			local ring = finale.ring
			local popping = ring ~= nil and os.clock() - ring.at < 0.4
			local closing = (finale.phase == "Grip" or finale.phase == "Lift")
				and now >= finale.beatAt - finale.lead
				and now <= finale.beatAt + finale.beatWindow
			beatRing.Visible = closing or popping
			if closing then
				local k = math.clamp((finale.beatAt - now) / finale.lead, 0, 1)
				local onBeat = math.abs(now - finale.beatAt) <= finale.beatWindow
				beatScale.Scale = 1 + 1.6 * k
				beatCloser.Visible = true
				beatCloserStroke.Transparency = math.clamp(k * 1.5 - 0.9, 0, 0.8)
				beatTarget.Color = if onBeat then Color3.fromRGB(255, 255, 230) else GOLD
				beatTarget.Thickness = if onBeat then 11 else 7
				beatLabel.Text =
					Texts.Get(if finale.phase == "Grip" then "PumpGod.SuplexGrab" else "PumpGod.SuplexHeave")
				beatLabel.TextColor3 = Color3.fromRGB(255, 245, 210)
			elseif popping and ring then
				local e = (os.clock() - ring.at) / 0.4
				beatCloser.Visible = false
				beatScale.Scale = 1
				beatTarget.Color = if ring.good then GOLD else RED
				beatTarget.Thickness = 7 + 10 * (1 - e)
				beatLabel.Text = Texts.Get(if ring.good then "PumpGod.SuplexPerfect" else "PumpGod.SuplexMissed")
				beatLabel.TextColor3 = if ring.good then GOLD else RED
			end
		end
		-- Spectateur : bouton ENCOURAGER (il gonfle un instant à chaque appui ; gris quand il n'en reste plus)
		local cheering = canCheer(current)
		cheerButton.Visible = cheering
		if cheering then
			local pop = math.max(1 - (os.clock() - cheerPop) / 0.2, 0)
			cheerButton.Size = UDim2.fromOffset(120 + 12 * pop, 64 + 8 * pop)
			cheerButton.BackgroundColor3 = if current.cheersLeft > 0
				then Color3.fromRGB(255, 120, 170)
				else Color3.fromRGB(120, 110, 120)
		end
		if not flexButton.Visible then
			if current.god then
				current.god:SetHittable(not current.ended and Zones.ServerNow() < current.windedUntil)
			end
			return
		end
		local left = math.clamp((rollReadyAt - os.clock()) / ROLL.Cooldown, 0, 1)
		rollShade.Size = UDim2.fromScale(1, left)
		local root = rootOf(player)
		if root then
			-- Gris : FLEX ne fait rien ici. Jaune qui gonfle et dégonfle : une action est possible (frapper, ramasser,
			-- lancer, renvoyer, charger). Finale : jaune, il bat la mesure (gros sur chaque temps).
			local key, ready = flexContext(current, root)
			flexButton.Text = Texts.Get(key)
			if current.god then
				current.god:SetHittable(key == "PumpGod.PunchNow" or key == "PumpGod.ThrowNow")
			end
			local now = os.clock()
			local style = PumpGod.FlexButton
			local beat = now >= current.beatFrom and now <= current.beatTo
			finale = current.finale
			local scale = 1
			if finale then
				local serverNow = Zones.ServerNow()
				beat = math.abs(serverNow - finale.beatAt) <= finale.beatWindow
					or (finale.phase == "Aim" and aimMeter(finale, serverNow) >= 1 - finale.window)
				scale = 1
					+ style.BeatGrow * math.max(1 - (os.clock() - tapPop) / 0.12, 0)
					+ (if beat then style.BeatGrow else 0)
			elseif ready then
				scale = 1 + style.Pulse * (0.5 + 0.5 * math.sin(now * style.PulseSpeed))
			end
			if beat and not finale then
				scale += style.BeatGrow * 0.5
			end
			flexScale.Scale = scale
			flexButton.BackgroundColor3 = if beat then style.Beat elseif ready then style.Ready else style.Idle
			flexButton.TextColor3 = if ready or beat then style.ReadyText else style.IdleText
			flexStroke.Color = if beat then GOLD elseif ready then style.ReadyStroke else style.IdleStroke
			flexStroke.Thickness = if beat then 6 elseif ready then 4 else 2
			flexStroke.Transparency = if ready or beat then 0 else 0.5
		end
	end)
end

return PumpGodController
