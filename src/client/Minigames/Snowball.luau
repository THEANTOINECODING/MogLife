-- Mini-jeu « Snowball » (boss de saison : Jingles, chef des lutins, D140) : bataille de boules de neige au
-- lance-pierre. Un lutin surgit derrière un des murs de neige ; on pose le pouce n'importe où, on TIRE EN ARRIÈRE
-- (la cible et la trajectoire en pointillés suivent), on lâche pour lancer. Une boule par lutin : en plein = Perfect,
-- de justesse = Good, à côté ou lutin rentré avant = raté. Un tir trop court (pouce à peine tiré) est annulé.
-- Surprises : niveau GiftLevel, un lutin porteur de cadeau surgit aussi (le toucher = raté) ; niveau WindLevel, du
-- vent (flèche en haut) dévie la boule et les lutins se déplacent derrière leur mur.
-- Clavier : flèches / ZQSD pour viser, Espace pour lancer ; manette : stick et A ; souris : même geste qu'au doigt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Kit = require(script.Parent.Parent.MinigameKit)
local Ui = require(script.Parent.Parent.Ui)

local SETTINGS = Balance.Minigames.Snowball
local ORIGIN = Vector2.new(0.5, 0.9) -- d'où part la boule (le lance-pierre, en bas)
local WALLS = { 0.2, 0.5, 0.8 } -- milieu de chaque mur (X)
local WALL_Y = 0.36 -- haut des murs
local DOTS = 7

local SNOW = Color3.fromRGB(240, 248, 255)
local SNOW_SHADE = Color3.fromRGB(190, 215, 240)

local Snowball = {}

type Elf = {
	wall: number,
	gift: boolean,
	label: TextLabel,
	shownAt: number,
	hideAt: number,
	sway: number,
	x: number,
	up: number, -- 0 caché, 1 sorti
	done: boolean,
}

function Snowball.new(parent: GuiObject, interval: number, onRep: (string) -> (), options)
	local self = Kit.new(parent, interval, onRep, options)
	local panel = self:Panel(UDim2.fromOffset(360, 400))
	local rng = self:Random()

	local area = Ui.create("Frame", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		BackgroundColor3 = Color3.fromRGB(120, 170, 225),
		ClipsDescendants = true,
		Parent = panel,
	}, {
		Ui.corner(UDim.new(0, 12)),
		Ui.gradient(Color3.fromRGB(150, 195, 240), Color3.fromRGB(70, 110, 175)),
	})
	-- Sol enneigé, flocons qui tombent
	Ui.create("Frame", {
		Position = UDim2.fromScale(0, WALL_Y + 0.08),
		Size = UDim2.fromScale(1, 1 - WALL_Y - 0.08),
		BackgroundColor3 = SNOW,
		ZIndex = 1,
		Parent = area,
	}, { Ui.gradient(Color3.new(1, 1, 1), SNOW_SHADE, 90) })
	local flakes = {}
	for index = 1, 14 do
		local flake = self:Emoji(area, "❄️", 12 + (index % 3) * 4, 2)
		flake.TextTransparency = 0.35
		flakes[index] =
			{ label = flake, x = rng:NextNumber(), y = rng:NextNumber(), speed = 0.05 + rng:NextNumber() * 0.06 }
	end

	-- Murs de neige : le lutin est dessiné DERRIÈRE (ZIndex plus bas) et surgit au-dessus
	local wallFrames = {}
	for index, x in WALLS do
		wallFrames[index] = Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(x, WALL_Y),
			Size = UDim2.fromScale(0.26, 0.14),
			BackgroundColor3 = SNOW,
			ZIndex = 5,
			Parent = area,
		}, {
			Ui.corner(UDim.new(0.4, 0)),
			Ui.stroke(SNOW_SHADE, 2, 0),
			Ui.gradient(Color3.new(1, 1, 1), SNOW_SHADE),
		})
	end

	-- Lance-pierre, cible, trajectoire, boule
	local sling = self:Emoji(area, "🧤", 44, 9)
	sling.Position = UDim2.fromScale(ORIGIN.X, ORIGIN.Y + 0.03)
	local crosshair = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.12, 0.12),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 8,
		Parent = area,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.fromRGB(255, 80, 80), 3, 0.1) })
	local dots = {}
	for index = 1, DOTS do
		dots[index] = Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(8, 8),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.25,
			Visible = false,
			ZIndex = 8,
			Parent = area,
		}, { Ui.corner(UDim.new(1, 0)) })
	end
	local ball = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		ZIndex = 10,
		Parent = area,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(SNOW_SHADE, 2, 0) })
	local wind = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.02),
		Size = UDim2.fromScale(0.5, 0.08),
		Text = "",
		Visible = false,
		ZIndex = 12,
		Parent = area,
	})
	wind.AutoLocalize = false

	local elves: { Elf } = {}
	local current: Elf? = nil -- le lutin à toucher
	local nextElfAt = os.clock() + SETTINGS.FirstDelay
	local windNow = 0
	local flying: { from: Vector2, to: Vector2, at: number }? = nil
	local aim = Vector2.new(0.5, WALL_Y)
	local pullStart: Vector2? = nil
	local pullInput: InputObject? = nil
	local keyAim = false -- visée au clavier / à la manette (cible visible sans pouce posé)

	local function toArea(pixels: Vector2): Vector2
		local size = area.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return Vector2.zero
		end
		return pixels / size
	end

	-- Point d'arrivée de la boule pour un tir « tiré » de `pull` (pixels, vers le bas = vers soi)
	local function aimFromPull(pull: Vector2): Vector2
		local target = ORIGIN - toArea(pull) * SETTINGS.AimGain
		return Vector2.new(math.clamp(target.X, 0.04, 0.96), math.clamp(target.Y, 0.08, 0.86))
	end

	-- Trajectoire : un arc qui monte au-dessus de la ligne droite (vue en surplomb inclinée)
	local function arcPoint(from: Vector2, to: Vector2, t: number): Vector2
		local point = from:Lerp(to, t)
		return point - Vector2.new(0, math.sin(t * math.pi) * SETTINGS.ArcHeight * (from - to).Magnitude)
	end

	local function showAim(visible: boolean)
		crosshair.Visible = visible
		for index, dot in dots do
			dot.Visible = visible
			if visible then
				local p = arcPoint(ORIGIN, aim, index / (DOTS + 1))
				dot.Position = UDim2.fromScale(p.X, p.Y)
			end
		end
		if visible then
			crosshair.Position = UDim2.fromScale(aim.X, aim.Y)
		end
	end

	local function spawnElf(wall: number, gift: boolean): Elf
		local label = self:Emoji(area, if gift then "🎁" else "🧝", 54, 4)
		local now = os.clock()
		local elf: Elf = {
			wall = wall,
			gift = gift,
			label = label,
			shownAt = now,
			hideAt = now + SETTINGS.ShowTime * (0.5 + 0.5 * self.timingScale), -- moins de temps à chaque manche
			sway = rng:NextNumber() * math.pi * 2,
			x = WALLS[wall],
			up = 0,
			done = false,
		}
		if gift then
			-- Lutin porteur de cadeau : le cadeau devant, le lutin derrière
			local carrier = self:Emoji(label, "🧝", 50, 3)
			carrier.Position = UDim2.fromScale(0.5, 0.2)
			label.ZIndex = 4
		end
		table.insert(elves, elf)
		return elf
	end

	local function nextElf()
		local wall = rng:NextInteger(1, #WALLS)
		current = spawnElf(wall, false)
		if self.level >= SETTINGS.GiftLevel and rng:NextNumber() < SETTINGS.GiftChance then
			self:Announce("Minigame.Twist.Snowball.Gift")
			local other = (wall + rng:NextInteger(0, 1)) % #WALLS + 1
			spawnElf(other, true)
		end
		if self.level >= SETTINGS.WindLevel then
			self:Announce("Minigame.Twist.Snowball.Wind")
			windNow = (rng:NextNumber() * 2 - 1) * SETTINGS.WindMax
			local strength = math.ceil(math.abs(windNow) / SETTINGS.WindMax * 3)
			wind.Visible = strength > 0
			wind.Text = string.rep(if windNow < 0 then "◀" else "▶", strength) .. " 💨"
		end
	end

	local function resolve(quality: string, at: GuiObject?)
		local elf = current
		current = nil
		if elf then
			elf.done = true
			elf.hideAt = math.min(elf.hideAt, os.clock() + 0.25)
			if quality ~= "Miss" then
				elf.label.Text = "😵"
			end
		end
		self:Rep(quality, at)
		nextElfAt = os.clock() + SETTINGS.Gap
	end

	local function throw()
		if flying or not current or current.up < 0.6 then
			self:Nope(sling)
			return
		end
		local target = aim + Vector2.new(windNow, 0)
		flying = { from = ORIGIN, to = target, at = os.clock() }
		ball.Visible = true
		Kit.Sound("SceneTouch", 1.2)
		self:HideGuide()
	end

	local function land(at: Vector2)
		ball.Visible = false
		local splash = self:Emoji(area, "💥", 40, 11)
		splash.Position = UDim2.fromScale(at.X, at.Y)
		TweenService:Create(splash, TweenInfo.new(0.35), { TextTransparency = 1, Size = UDim2.fromOffset(64, 64) })
			:Play()
		task.delay(0.4, function()
			splash:Destroy()
		end)
		local elf = current
		if not elf then
			return
		end
		-- Le lutin porteur de cadeau touché : raté
		for _, other in elves do
			if other.gift and not other.done and other.up > 0.5 then
				local center = Vector2.new(other.x, WALL_Y - 0.05)
				if (at - center).Magnitude <= SETTINGS.GoodRadius then
					other.done = true
					other.hideAt = os.clock() + 0.2
					other.label.Text = "😭"
					Kit.Sound("SceneImpact", 0.7)
					resolve("Miss", splash)
					return
				end
			end
		end
		local center = Vector2.new(elf.x, WALL_Y - 0.05)
		local distance = (at - center).Magnitude
		local quality = self:GradeError(distance, SETTINGS.PerfectRadius, SETTINGS.GoodRadius)
		if quality ~= "Miss" then
			Kit.Sound("SceneImpact", if quality == "Perfect" then 1.4 else 1.1)
		end
		resolve(quality, splash)
	end

	-- Pouce / souris : poser, tirer en arrière, lâcher
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	self:Connect(Kit.Input.InputBegan, function(input)
		if isPress(input) and pullInput == nil and not self:_overButton(input.Position) then
			pullInput = input
			pullStart = Vector2.new(input.Position.X, input.Position.Y)
			keyAim = false
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			throw()
		end
	end)
	self:Connect(Kit.Input.InputChanged, function(input)
		if not pullStart then
			return
		end
		local mouse = pullInput ~= nil
			and pullInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input == pullInput or mouse then
			local pull = Vector2.new(input.Position.X, input.Position.Y) - pullStart
			aim = aimFromPull(pull)
			showAim(pull.Magnitude >= SETTINGS.MinPull)
		end
	end)
	self:Connect(Kit.Input.InputEnded, function(input)
		if input ~= pullInput or not pullStart then
			return
		end
		local pull = Vector2.new(input.Position.X, input.Position.Y) - pullStart
		pullInput = nil
		pullStart = nil
		showAim(false)
		if pull.Magnitude >= SETTINGS.MinPull then
			aim = aimFromPull(pull)
			throw()
		end
	end)

	self:Guide(panel, "SwipeDown")

	self:OnStep(function(dt)
		local now = os.clock()
		-- Flocons
		for _, flake in flakes do
			flake.y = (flake.y + flake.speed * dt) % 1.05
			flake.label.Position = UDim2.fromScale(flake.x + math.sin(now + flake.y * 6) * 0.02, flake.y)
		end
		-- Visée au clavier / stick : la cible se déplace, toujours visible
		local held = self:HeldDirection()
		if held.Magnitude > 0 and not pullStart then
			keyAim = true
			aim += held * SETTINGS.KeySpeed * dt
			aim = Vector2.new(math.clamp(aim.X, 0.04, 0.96), math.clamp(aim.Y, 0.08, 0.86))
		end
		if keyAim and not pullStart then
			showAim(true)
		end

		-- Nouveau lutin
		if not current and not flying and now >= nextElfAt then
			nextElf()
		end
		-- Lutins : sortie, balancement (vent), retour derrière le mur
		for index = #elves, 1, -1 do
			local elf = elves[index]
			local target = if now < elf.hideAt then 1 else 0
			elf.up += (target - elf.up) * math.min(dt * SETTINGS.PopSpeed, 1)
			if self.level >= SETTINGS.WindLevel and not elf.done then
				elf.x = WALLS[elf.wall] + math.sin(now * SETTINGS.SlideSpeed + elf.sway) * SETTINGS.SlideRange
			end
			elf.label.Position = UDim2.fromScale(elf.x, WALL_Y + 0.07 - elf.up * 0.12)
			if now >= elf.hideAt and elf.up < 0.05 then
				elf.label:Destroy()
				table.remove(elves, index)
			end
		end
		-- Le lutin à toucher rentre sans avoir été touché : raté
		if current and not flying and now >= current.hideAt then
			resolve("Miss", wallFrames[current.wall])
		end
		-- Boule en vol
		if flying then
			local t = math.min((now - flying.at) / SETTINGS.FlightTime, 1)
			local p = arcPoint(flying.from, flying.to, t)
			ball.Position = UDim2.fromScale(p.X, p.Y)
			local size = 22 + math.sin(t * math.pi) * 16 - t * 8
			ball.Size = UDim2.fromOffset(size, size)
			if t >= 1 then
				local landing = flying.to
				flying = nil
				land(landing)
			end
		end
	end)

	-- État de la partie pour les tests automatiques : ne change rien au jeu
	function self.Probe()
		return {
			target = if current then Vector2.new(current.x, WALL_Y - 0.05) else nil,
			up = if current then current.up else 0,
			wind = windNow,
			size = area.AbsoluteSize,
			origin = ORIGIN,
			gain = SETTINGS.AimGain,
		}
	end

	return self
end

return Snowball
