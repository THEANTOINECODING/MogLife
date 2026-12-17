-- Mini-jeu « SleighLift » (finale du combat de Swole Santa, D140) : soulever le traîneau chargé de Santa à DEUX
-- POUCES EN ÉQUILIBRE. Le pouce gauche lève le bout gauche, le pouce droit le bout droit : les deux appuyés, le
-- traîneau monte, à condition que la barre reste droite (zone verte). Santa gigote : la barre penche d'un côté ou de
-- l'autre, on relâche un instant le côté trop haut pour la redresser. Chaque palier atteint est une répétition,
-- notée sur la pente moyenne pendant la montée (Perfect, Good). Trop penché trop longtemps : le traîneau retombe d'un
-- palier (raté). Surprise (niveau KickLevel) : Santa donne des coups de botte (la pente saute d'un coup).
-- Clavier : A / D ou flèches (maintenir) ; manette : gâchettes ou croix ; souris : clic à gauche ou à droite.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Kit = require(script.Parent.Parent.MinigameKit)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Ui = require(script.Parent.Parent.Ui)

local SETTINGS = Balance.Minigames.SleighLift
local GREEN = Color3.fromRGB(90, 220, 110)
local RED = Color3.fromRGB(235, 60, 60)
local GOLD = Color3.fromRGB(255, 205, 70)

local SleighLift = {}

function SleighLift.new(parent: GuiObject, interval: number, onRep: (string) -> (), options)
	local self = Kit.new(parent, interval, onRep, options)
	local panel = self:WidePanel(SETTINGS.PanelHeight)
	local rng = self:Random()

	local area = Ui.create("Frame", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		BackgroundColor3 = Color3.fromRGB(30, 40, 75),
		ClipsDescendants = true,
		Parent = panel,
	}, {
		Ui.corner(UDim.new(0, 12)),
		Ui.gradient(Color3.fromRGB(45, 60, 110), Color3.fromRGB(20, 25, 50)),
	})

	-- Jauge de hauteur (à gauche) : un cran par palier
	local needed = SETTINGS.Notches
	local meter = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.07, 0.5),
		Size = UDim2.fromScale(0.045, 0.86),
		BackgroundColor3 = Color3.fromRGB(15, 18, 35),
		ZIndex = 2,
		Parent = area,
	}, { Ui.corner(UDim.new(0.5, 0)), Ui.stroke(Color3.fromRGB(120, 140, 200), 2, 0.2) })
	local fill = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = GOLD,
		ZIndex = 3,
		Parent = meter,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	for k = 1, needed - 1 do
		Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 1 - k / needed),
			Size = UDim2.new(1.6, 0, 0, 2),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.4,
			ZIndex = 4,
			Parent = meter,
		})
	end
	local star = self:Emoji(meter, "⭐", 26, 5)
	star.Position = UDim2.fromScale(0.5, -0.04)

	-- La barre du traîneau, qui penche ; zone verte (droite) dessinée derrière
	local pivot = UDim2.fromScale(0.54, 0.5)
	local zone = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pivot,
		Size = UDim2.fromScale(0.8, 0.1),
		BackgroundColor3 = GREEN,
		BackgroundTransparency = 0.82,
		ZIndex = 2,
		Parent = area,
	}, { Ui.corner(UDim.new(0.5, 0)) })
	local bar = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pivot,
		Size = UDim2.fromScale(0.72, 0.05),
		BackgroundColor3 = Color3.fromRGB(200, 40, 50),
		ZIndex = 4,
		Parent = area,
	}, { Ui.corner(UDim.new(0.5, 0)), Ui.stroke(GOLD, 3, 0) })
	local sled = self:Emoji(bar, "🛷", 54, 5)
	sled.Position = UDim2.fromScale(0.5, -0.9)
	local santa = self:Emoji(bar, "🎅", 42, 6)
	santa.Position = UDim2.fromScale(0.5, -1.9)
	-- Les deux mains (une par pouce) aux bouts de la barre : elles s'allument quand on appuie. Sous chacune, ce qu'il
	-- faut faire de ce côté (D148 : la finale doit se comprendre sans lire l'aide) : « HOLD » ou « LET GO! »
	local hands = {}
	local orders = {}
	for _, side in { "Left", "Right" } do
		local hand = self:Emoji(bar, "✊", 40, 6)
		hand.AnchorPoint = Vector2.new(0.5, 0)
		hand.Position = UDim2.fromScale(if side == "Left" then 0.06 else 0.94, 1.1)
		hand.TextTransparency = 0.5
		hands[side] = hand
		orders[side] = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(if side == "Left" then 0.24 else 0.85, 0.8), -- à droite de la jauge de hauteur
			Size = UDim2.fromScale(0.26, 0.13),
			Text = Texts.Get("SleighLift.Hold"),
			TextColor3 = Color3.new(1, 1, 1),
			ZIndex = 7,
			Parent = area,
		})
	end
	-- Consigne du moment, en haut : tenir les deux côtés, ça monte, ou lâcher le côté trop haut
	local coach = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.54, 0.03),
		Size = UDim2.fromScale(0.8, 0.16),
		Text = Texts.Get("SleighLift.HoldBoth"),
		TextColor3 = GOLD,
		ZIndex = 7,
		Parent = area,
	})

	local held: { [string]: boolean } = {}
	local tilt = 0 -- -1 (bout gauche en bas) … 1 (bout droit en bas)
	local drift = 0
	local nextDriftAt = 0
	local progress = 0 -- 0 … 1 dans le palier en cours
	local notch = 0
	local tiltSum, tiltTime = 0, 0
	local overSince: number? = nil
	local kickAt = os.clock() + SETTINGS.KickEvery
	local level = self.level or 0
	local driftSpeed = SETTINGS.Drift + SETTINGS.DriftPerLevel * level

	local function press(side: string)
		held[side] = true
	end
	local function release(side: string)
		held[side] = nil
	end
	self:OnSide(press, release)
	self:Guide(area, "Sides")

	local function setNotchFill()
		fill.Size = UDim2.fromScale(1, math.clamp((notch + progress) / needed, 0, 1))
	end

	self:OnStep(function(dt: number)
		local now = os.clock()
		-- Santa gigote : la barre est poussée d'un côté, qui change de temps en temps
		if now >= nextDriftAt then
			drift = (if rng:NextNumber() < 0.5 then -1 else 1) * driftSpeed * (0.6 + rng:NextNumber() * 0.6)
			nextDriftAt = now + SETTINGS.DriftChange * (0.6 + rng:NextNumber() * 0.8)
		end
		if level >= SETTINGS.KickLevel and now >= kickAt then
			kickAt = now + SETTINGS.KickEvery * (0.7 + rng:NextNumber() * 0.6)
			tilt += (if rng:NextNumber() < 0.5 then -1 else 1) * SETTINGS.Kick
			self:Announce("Minigame.Twist.SleighLift.Kick")
			self:Shake(0.6)
		end
		-- Lever un bout le fait remonter (tilt > 0 : bout droit en bas, la barre tourne dans le sens horaire)
		local push = drift
		if held.Left then
			push += SETTINGS.Lift
		end
		if held.Right then
			push -= SETTINGS.Lift
		end
		-- Les deux bouts levés : chacun compense l'autre, seule la dérive reste
		if held.Left and held.Right then
			push = drift
		end
		tilt = math.clamp(tilt + push * dt, -1, 1)
		local levelOk = math.abs(tilt) <= SETTINGS.LevelZone

		if held.Left and held.Right and levelOk then
			progress += dt / (interval * SETTINGS.NotchTime)
			tiltSum += math.abs(tilt) * dt
			tiltTime += dt
		elseif not (held.Left or held.Right) then
			progress = math.max(progress - dt * SETTINGS.Sink, 0)
		end

		-- Trop penché trop longtemps : le traîneau retombe d'un palier
		if math.abs(tilt) >= SETTINGS.FallTilt then
			overSince = overSince or now
			if now - (overSince :: number) >= SETTINGS.FallTime then
				overSince = nil
				progress = 0
				notch = math.max(notch - 1, 0)
				tilt = 0
				tiltSum, tiltTime = 0, 0
				self:Shake(1)
				self:Rep("Miss", bar)
			end
		else
			overSince = nil
		end

		-- Palier atteint (une répétition), noté sur la pente moyenne pendant la montée
		if progress >= 1 and self:RepReady() then
			local mean = if tiltTime > 0 then tiltSum / tiltTime else 0
			local quality = self:GradeError(mean, SETTINGS.PerfectTilt, SETTINGS.GoodTilt)
			notch = math.min(notch + 1, needed)
			progress = 0
			tiltSum, tiltTime = 0, 0
			self:Rep(quality, bar)
		end
		progress = math.min(progress, 1)

		bar.Rotation = tilt * SETTINGS.MaxAngle
		bar.BackgroundColor3 = if levelOk then Color3.fromRGB(200, 40, 50) else RED:Lerp(Color3.new(1, 1, 1), 0.2)
		zone.BackgroundTransparency = if levelOk then 0.72 else 0.9
		for side, hand in hands do
			hand.TextTransparency = if held[side] then 0 else 0.5
		end
		-- Le côté haut : bout gauche quand la barre penche à droite (tilt > 0), et inversement
		local high = if tilt > SETTINGS.CoachTilt then "Left" elseif tilt < -SETTINGS.CoachTilt then "Right" else nil
		local flash = 0.5 + 0.5 * math.sin(now * 14)
		for side, order in orders do
			if side == high then
				order.Text = Texts.Get("SleighLift.LetGo")
				order.TextColor3 = RED:Lerp(Color3.new(1, 1, 1), flash * 0.5)
			else
				order.Text = Texts.Get("SleighLift.Hold")
				order.TextColor3 = if held[side] then GREEN else Color3.new(1, 1, 1)
			end
		end
		if high then
			coach.Text = Texts.Get(if high == "Left" then "SleighLift.LetGoLeft" else "SleighLift.LetGoRight")
			coach.TextColor3 = RED:Lerp(Color3.new(1, 1, 1), flash * 0.5)
		elseif held.Left and held.Right then
			coach.Text = Texts.Get("SleighLift.Lifting")
			coach.TextColor3 = GREEN
		else
			coach.Text = Texts.Get("SleighLift.HoldBoth")
			coach.TextColor3 = GOLD
		end
		santa.Rotation = math.sin(now * 9) * 6 + tilt * 12
		setNotchFill()
	end)
	return self
end

return SleighLift
