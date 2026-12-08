-- Mini-jeu « Antlers » (boss de saison : Rudolph, le renne bodybuildé, D140) : corne contre corne. Geste : TOURNER.
-- Le doigt fait le tour du cadran (comme une molette, n'importe où dans le panneau) : nos bois pivotent. Il faut les
-- caler sur l'angle des bois de Rudolph (fantôme doré) et TENIR un court instant (l'anneau se remplit) : CLAC. Un angle
-- calé = une répétition : vite = Perfect, plus lentement = Good, trop lent = raté (Rudolph pousse, on recule).
-- Surprises : niveau ForceLevel, Rudolph force (son angle glisse pendant qu'on le suit) ; niveau DoubleLevel, double
-- prise (deux angles à caler d'affilée, moins de temps).
-- Clavier : gauche / droite (maintenir) ; manette : stick ou croix ; souris : même geste qu'au doigt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Kit = require(script.Parent.Parent.MinigameKit)
local Ui = require(script.Parent.Parent.Ui)

local SETTINGS = Balance.Minigames.Antlers
local BROWN = Color3.fromRGB(150, 95, 55)
local BROWN_DARK = Color3.fromRGB(95, 55, 30)
local GOLD = Color3.fromRGB(255, 205, 70)
local GREEN = Color3.fromRGB(90, 230, 120)
local RED = Color3.fromRGB(235, 70, 60)

local Antlers = {}

-- Écart signé le plus court entre deux angles (degrés, -180 … 180)
local function wrap(angle: number): number
	return (angle + 180) % 360 - 180
end

function Antlers.new(parent: GuiObject, interval: number, onRep: (string) -> (), options)
	local self = Kit.new(parent, interval, onRep, options)
	local panel = self:Panel(UDim2.fromOffset(360, 400))
	local rng = self:Random()

	-- L'écurie : fond bois chaud, paille au sol
	local area = Ui.create("Frame", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		BackgroundColor3 = BROWN,
		ClipsDescendants = true,
		Parent = panel,
	}, {
		Ui.corner(UDim.new(0, 12)),
		Ui.gradient(Color3.fromRGB(120, 70, 45), Color3.fromRGB(60, 35, 25)),
	})
	for index = 1, 5 do
		Ui.create("Frame", {
			Position = UDim2.fromScale(0, index * 0.17),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = BROWN_DARK,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = area,
		})
	end

	-- Rudolph en face (en haut), qui souffle par les naseaux quand il pousse
	local blitz = self:Emoji(area, "🦌", 58, 3)
	blitz.Position = UDim2.fromScale(0.5, 0.12)
	local nose = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.17),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = RED,
		ZIndex = 4,
		Parent = area,
	}, { Ui.corner(UDim.new(1, 0)) })

	-- Le cadran : anneau, repère des bois de Rudolph (fantôme doré), nos bois (barre marron), anneau de prise
	local dial = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromScale(0.78, 0.78),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundColor3 = Color3.fromRGB(40, 25, 20),
		BackgroundTransparency = 0.35,
		ZIndex = 2,
		Parent = area,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(BROWN_DARK, 4, 0) })
	local lockRing = Ui.create("UIStroke", {
		Color = GREEN,
		Thickness = 6,
		Transparency = 1,
		Parent = dial,
	})

	-- Une « paire de bois » : une barre qui part du centre, avec la pointe au bout
	local function antler(color: Color3, tip: string, transparency: number, z: number): (Frame, TextLabel)
		local arm = Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.1, 0.92),
			BackgroundTransparency = 1,
			ZIndex = z,
			Parent = dial,
		})
		Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.02),
			Size = UDim2.fromScale(0.55, 0.48),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency,
			ZIndex = z,
			Parent = arm,
		}, { Ui.corner(UDim.new(0.5, 0)) })
		local point = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.04),
			Size = UDim2.fromOffset(40, 40),
			Text = tip,
			TextTransparency = transparency * 0.6,
			TextStrokeTransparency = 1,
			ZIndex = z + 1,
			Parent = arm,
		})
		return arm, point
	end
	local ghost, ghostTip = antler(GOLD, "✨", 0.45, 3)
	local mine, mineTip = antler(BROWN, "🦌", 0, 5)
	mineTip.TextScaled = true
	ghostTip.TextScaled = true
	-- Second angle de la double prise : un petit repère qui attend son tour
	local nextGhost = antler(GOLD, "", 0.8, 3)
	nextGhost.Visible = false
	-- Le moyeu (nos fronts qui se touchent)
	Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.2, 0.2),
		BackgroundColor3 = BROWN_DARK,
		ZIndex = 7,
		Parent = dial,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(GOLD, 2, 0.3) })
	-- Temps restant : un arc fin sous le cadran
	local track = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.6, 0.02),
		BackgroundColor3 = Color3.fromRGB(40, 25, 20),
		ZIndex = 4,
		Parent = area,
	}, { Ui.corner(UDim.new(1, 0)) })
	local timeFill = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GOLD,
		ZIndex = 5,
		Parent = track,
	}, { Ui.corner(UDim.new(1, 0)) })

	local angle = 0 -- nos bois (degrés, 0 = droit vers le haut)
	local targets: { number } = {} -- angles à caler (le premier est le courant)
	local target = 0
	local shownAt = os.clock()
	local limit = SETTINGS.TimeLimit
	local hold = 0
	local nextAt = os.clock() + SETTINGS.FirstDelay
	local active = false
	local force = 0
	local moved = false -- le joueur a tourné depuis l'apparition de l'angle (sinon l'angle qui glisse se calerait seul)
	local forceUntil = 0

	local function randomAngle(from: number): number
		for _ = 1, 12 do
			local candidate = (rng:NextNumber() * 2 - 1) * SETTINGS.Range
			if math.abs(wrap(candidate - from)) >= SETTINGS.MinMove then
				return candidate
			end
		end
		return if from > 0 then -SETTINGS.Range * 0.7 else SETTINGS.Range * 0.7
	end

	local function newTargets()
		table.clear(targets)
		local double = self.level >= SETTINGS.DoubleLevel
		if double then
			self:Announce("Minigame.Twist.Antlers.Double")
		end
		local first = randomAngle(angle)
		table.insert(targets, first)
		if double then
			table.insert(targets, randomAngle(first))
		end
		target = targets[1]
		shownAt = os.clock()
		-- Moins de temps aux dernières manches ; la double prise donne un peu plus pour deux angles
		limit = SETTINGS.TimeLimit * (0.5 + 0.5 * self.timingScale) * (if double then SETTINGS.DoubleTime else 1)
		hold = 0
		moved = false
		active = true
		if self.level >= SETTINGS.ForceLevel then
			self:Announce("Minigame.Twist.Antlers.Push")
		end
	end

	local function clack(quality: string)
		active = false
		hold = 0
		nextGhost.Visible = false
		local burst = self:Emoji(dial, if quality == "Miss" then "💨" else "💥", 48, 9)
		burst.Position = UDim2.fromScale(0.5, 0.5)
		TweenService:Create(burst, TweenInfo.new(0.35), { TextTransparency = 1, Size = UDim2.fromOffset(80, 80) })
			:Play()
		task.delay(0.4, function()
			burst:Destroy()
		end)
		if quality ~= "Miss" then
			Kit.Sound("SceneImpact", if quality == "Perfect" then 1.3 else 1.05)
			blitz.Text = "😵"
			self:Shake(3)
		else
			-- Rudolph l'emporte : il pousse, on recule
			blitz.Text = "😤"
		end
		task.delay(SETTINGS.Gap, function()
			if not self.destroyed then
				blitz.Text = "🦌"
			end
		end)
		self:Rep(quality, dial)
		nextAt = os.clock() + SETTINGS.Gap
	end

	-- Doigt / souris : l'angle du doigt autour du centre du cadran fait tourner nos bois (comme une molette)
	local turning: InputObject? = nil
	local lastAngle: number? = nil
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	local function fingerAngle(position: Vector3): number?
		local center = dial.AbsolutePosition + dial.AbsoluteSize / 2
		local offset = Vector2.new(position.X, position.Y) - center
		if offset.Magnitude < SETTINGS.MinRadius then
			return nil -- trop près du centre : l'angle sauterait
		end
		return math.deg(math.atan2(offset.X, -offset.Y))
	end
	self:Connect(Kit.Input.InputBegan, function(input)
		if isPress(input) and turning == nil and not self:_overButton(input.Position) then
			turning = input
			lastAngle = fingerAngle(input.Position)
		end
	end)
	self:Connect(Kit.Input.InputChanged, function(input)
		if not turning then
			return
		end
		local mouse = turning.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input ~= turning and not mouse then
			return
		end
		local now = fingerAngle(input.Position)
		if now and lastAngle then
			angle = math.clamp(angle + wrap(now - lastAngle) * SETTINGS.Gain, -SETTINGS.MaxAngle, SETTINGS.MaxAngle)
			moved = true
			self:HideGuide()
		end
		lastAngle = now or lastAngle
	end)
	self:Connect(Kit.Input.InputEnded, function(input)
		if input == turning then
			turning = nil
			lastAngle = nil
		end
	end)

	self:Guide(dial, "Circle")

	self:OnStep(function(dt)
		local now = os.clock()
		-- Clavier, croix, stick : tourner en maintenant
		local held = self:HeldDirection()
		if held.X ~= 0 then
			angle = math.clamp(angle + held.X * SETTINGS.KeySpeed * dt, -SETTINGS.MaxAngle, SETTINGS.MaxAngle)
			moved = true
		end

		if not active and now >= nextAt then
			newTargets()
		end
		if active then
			-- Rudolph force : son angle glisse, d'un côté puis de l'autre
			if self.level >= SETTINGS.ForceLevel then
				if now >= forceUntil then
					force = (if rng:NextNumber() < 0.5 then -1 else 1)
						* SETTINGS.ForceSpeed
						* (0.6 + rng:NextNumber() * 0.6)
					forceUntil = now + SETTINGS.ForceChange * (0.6 + rng:NextNumber() * 0.8)
				end
				target = math.clamp(target + force * dt, -SETTINGS.Range, SETTINGS.Range)
				if math.abs(target) >= SETTINGS.Range then
					force = -force
				end
			end
			local err = math.abs(wrap(angle - target))
			local aligned = moved and err <= SETTINGS.Tolerance
			hold = if aligned then hold + dt else math.max(hold - dt * 2, 0)
			if hold >= SETTINGS.HoldTime then
				table.remove(targets, 1)
				if #targets > 0 then
					-- Double prise : CLIC, l'angle suivant tout de suite
					target = targets[1]
					hold = 0
					Kit.Sound("SceneTouch", 1.3)
					self:Shake(1.5)
				else
					local elapsed = now - shownAt
					local perfect = SETTINGS.PerfectTime
						* self.timingScale
						* (if self.level >= SETTINGS.DoubleLevel then 2 else 1)
					clack(if elapsed <= perfect then "Perfect" else "Good")
				end
			elseif now - shownAt >= limit then
				clack("Miss")
			end
			lockRing.Transparency = 1 - math.clamp(hold / SETTINGS.HoldTime, 0, 1)
			ghost.Rotation = target
			ghost.Visible = active
			nextGhost.Visible = #targets > 1
			if #targets > 1 then
				nextGhost.Rotation = targets[2]
			end
			timeFill.Size = UDim2.fromScale(math.clamp(1 - (now - shownAt) / limit, 0, 1), 1)
			ghostTip.TextColor3 = if aligned then GREEN else GOLD
		else
			ghost.Visible = false
			lockRing.Transparency = 1
		end
		mine.Rotation = angle
		-- Rudolph souffle (nez qui bat) quand il force
		nose.Size = UDim2.fromOffset(12 + math.abs(math.sin(now * 8)) * (if force ~= 0 then 6 else 2), 12)
	end)

	-- État de la partie pour les tests automatiques : ne change rien au jeu
	function self.Probe()
		return { angle = angle, target = if active then target else nil, left = #targets, hold = hold }
	end
	-- Tests automatiques : pose nos bois sur un angle (comme un doigt très précis)
	function self.SetAngle(value: number)
		angle = math.clamp(value, -SETTINGS.MaxAngle, SETTINGS.MaxAngle)
		moved = true
	end

	return self
end

return Antlers
