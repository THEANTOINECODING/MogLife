-- Maîtrise des exercices côté client (D139, Config/Mastery.luau). Purement visuel : le serveur (MasteryService)
-- décide de l'XP, des niveaux et du bonus.
-- - Fenêtre « Mastery » (case du menu) : les 6 machines, médaille du rang, barre d'XP, bonus de Mog, prochaine
--   récompense. Pastille sur la case après une montée de niveau pas encore vue.
-- - Barre de maîtrise sur l'écran de fin de série (MinigameController.MountEndBar / ShowEnd) : l'XP gagné défile, la
--   barre se remplit, la médaille change de couleur au passage d'un niveau.
-- - Montée de niveau : grande célébration (ShopArt.Celebrate) après la barre de fin de série.
-- - Aura de maîtrise sur la machine pendant la série de N'IMPORTE QUEL joueur (attribut Mastery{exerciseId}) :
--   anneau de la couleur du rang qui tourne au sol, étincelles qui montent, lumière ; flammes à partir de Diamond,
--   éclairs à Legend.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Exercises = require(ReplicatedStorage.Shared.Config.Exercises)
local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local Stages = require(ReplicatedStorage.Shared.Config.Stages)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ground = require(script.Parent.Parent.Ground)
local ShopArt = require(script.Parent.Parent.ShopArt)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local UNRANKED = Color3.fromRGB(110, 105, 130)
local GREEN = Color3.fromRGB(70, 200, 95)
local PANEL = Color3.fromRGB(26, 17, 46)
local CARD = Color3.fromRGB(44, 33, 70)
local LOCKED = Color3.fromRGB(36, 32, 48)
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SPARK = "rbxasset://textures/particles/fire_sparks_main.dds"
local AURA_DISTANCE = 220 -- studs : au-delà, l'aura d'un autre joueur n'est pas dessinée (téléphones)

local UIController
local MinigameController
local SoundController

local MasteryController = {}

local xpById: { [string]: number } = {}
local stage = 1
local unseenLevelUp = false

-- Machines dans l'ordre de déblocage
local ORDER: { string } = {}
for exerciseId in Exercises do
	table.insert(ORDER, exerciseId)
end
table.sort(ORDER, function(a, b)
	local sa, sb = Exercises[a].requiredStage, Exercises[b].requiredStage
	return sa < sb or (sa == sb and a < b)
end)

local function rankColor(level: number): Color3
	local rank = Mastery.Ranks[level]
	return if rank then rank.color else UNRANKED
end

local function rankName(level: number): string
	local rank = Mastery.Ranks[level]
	return Texts.Get(`Mastery.Rank.{if rank then rank.id else "None"}`)
end

-- Niveau, part du niveau en cours (0 à 1), XP du niveau et du suivant
local function progressOf(xp: number): (number, number, number, number?)
	local level = Mastery.LevelFor(xp)
	local low, high = Mastery.Bounds(level)
	local fraction = if high then math.clamp((xp - low) / (high - low), 0, 1) else 1
	return level, fraction, low, high
end

local function percent(bonus: number): string
	return Format.Short(math.floor(bonus * 100 + 0.5))
end

-- ------------------------------------------------------------------ médaille

type Medal = { frame: Frame, gradient: UIGradient, ring: UIStroke, level: TextLabel, scale: UIScale }

-- Médaille ronde : dégradé du rang, anneau clair, icône de la machine, niveau dans une pastille en bas
local function medal(parent: Instance, size: number, exerciseId: string, zIndex: number?): Medal
	local z = zIndex or 2
	local frame = Ui.create("Frame", {
		Name = "Medal",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = z,
		Parent = parent,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Ui.Ink, math.max(2, size * 0.05)) })
	local gradient = Ui.create("UIGradient", { Rotation = 90, Parent = frame })
	local inner = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = frame,
	}, { Ui.corner(UDim.new(1, 0)) })
	local ring = Ui.create("UIStroke", { Thickness = math.max(1.5, size * 0.035), Transparency = 0.2, Parent = inner })
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromScale(0.56, 0.56),
		Text = Texts.Get(`Mastery.Icon.{exerciseId}`),
		TextStrokeTransparency = 1,
		ZIndex = z + 1,
		Parent = frame,
	})
	local level = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.96),
		Size = UDim2.fromScale(0.62, 0.3),
		BackgroundColor3 = Ui.Ink,
		BackgroundTransparency = 0,
		Text = "0",
		TextStrokeTransparency = 1,
		ZIndex = z + 2,
		Parent = frame,
	})
	Ui.corner(UDim.new(1, 0)).Parent = level
	Ui.stroke(Color3.new(1, 1, 1), 1.5, 0.3).Parent = level
	local scale = Ui.create("UIScale", { Parent = frame })
	return { frame = frame, gradient = gradient, ring = ring, level = level, scale = scale }
end

local function paintMedal(m: Medal, level: number)
	local color = rankColor(level)
	local rank = Mastery.Ranks[level]
	m.gradient.Color = ColorSequence.new(Ui.shade(color, 1.35), Ui.shade(color, 0.6))
	m.ring.Color = if rank then rank.glow else Color3.fromRGB(180, 175, 200)
	m.level.Text = tostring(level)
	m.level.TextColor3 = if rank then rank.glow else Color3.new(1, 1, 1)
end

-- ------------------------------------------------------------------ fenêtre

type Card = {
	frame: Frame,
	medal: Medal,
	name: TextLabel,
	rank: TextLabel,
	fill: Frame,
	xp: TextLabel,
	nextLine: TextLabel,
	bonus: TextLabel,
	locked: TextLabel,
	content: Frame,
}

local gui: ScreenGui
local panel: Frame
local panelScale: UIScale
local titleLabel: TextLabel
local titleScale: UIScale
local list: ScrollingFrame
local footer: TextLabel
local cards: { [string]: Card } = {}
local windowOpen = false
local rays: Frame

local MAX_WIDTH, MAX_HEIGHT = 540, 680

local function layout()
	local area = gui.AbsoluteSize
	if area.X < 1 then
		return
	end
	local width = math.min(MAX_WIDTH, area.X - 20)
	local height = math.min(MAX_HEIGHT, area.Y - 16)
	panel.Size = UDim2.fromOffset(width, height)
	local compact = height < 470
	local headerHeight = if compact then 64 else 118
	titleLabel.Size = if compact then UDim2.new(0.6, 0, 0, 44) else UDim2.new(0.7, 0, 0, 62)
	local subtitle = panel:FindFirstChild("Subtitle") :: TextLabel
	subtitle.Visible = not compact
	list.Position = UDim2.fromOffset(0, headerHeight)
	list.Size = UDim2.new(1, 0, 1, -(headerHeight + 52))
end

-- Prochaine récompense d'une machine : rang suivant (et titre s'il en donne un)
local function nextText(level: number, exerciseId: string): string
	if level >= Mastery.MaxLevel then
		return Texts.Get("Mastery.Maxed")
	end
	local nextLevel = level + 1
	local rank = rankName(nextLevel)
	if table.find(Mastery.TitleLevels, nextLevel) then
		return Texts.Get("Mastery.NextTitle", {
			rank = rank,
			title = Texts.Get(`Nick.Title.Mastery{exerciseId}{nextLevel}`),
		})
	end
	return Texts.Get("Mastery.Next", { rank = rank, bonus = percent(nextLevel * Mastery.BonusPerLevel) })
end

local function render()
	if not gui then
		return
	end
	local total = 0
	for _, exerciseId in ORDER do
		local card = cards[exerciseId]
		local exercise = Exercises[exerciseId]
		local xp = xpById[exerciseId] or 0
		local level, fraction, _, high = progressOf(xp)
		total += level
		local unlocked = stage >= exercise.requiredStage
		card.content.Visible = unlocked
		card.locked.Visible = not unlocked
		card.frame.BackgroundColor3 = if unlocked then CARD else LOCKED
		paintMedal(card.medal, level)
		if not unlocked then
			local stageInfo = Stages.List[exercise.requiredStage - 1]
			local bossId = stageInfo and stageInfo.boss and stageInfo.boss.id or ""
			card.locked.Text = Texts.Get("Mastery.Locked", { boss = Texts.Get(`Boss.{bossId}`) })
			card.bonus.Visible = false
			continue
		end
		local color = rankColor(level)
		card.rank.Text = Texts.Get("Mastery.LevelRank", { level = level, rank = rankName(level) })
		card.rank.TextColor3 = if level > 0 then Ui.shade(color, 1.25) else Color3.fromRGB(190, 185, 210)
		card.fill.Size = UDim2.fromScale(fraction, 1)
		card.fill.BackgroundColor3 = if level > 0 then color else Color3.fromRGB(160, 150, 190)
		card.xp.Text = if high
			then Texts.Get("Mastery.Xp", { xp = Format.Short(math.floor(xp)), next = Format.Short(high) })
			else Texts.Get("Mastery.XpMax")
		card.nextLine.Text = nextText(level, exerciseId)
		card.bonus.Visible = true
		card.bonus.Text = if level > 0
			then Texts.Get("Mastery.Bonus", { bonus = percent(level * Mastery.BonusPerLevel) })
			else Texts.Get("Mastery.NoBonus")
		card.bonus.BackgroundColor3 = if level > 0 then GREEN else Color3.fromRGB(70, 62, 92)
	end
	footer.Text = Texts.Get("Mastery.Window.Footer", { levels = total, max = Mastery.MaxLevel * #ORDER })
end

local animation: RBXScriptConnection? = nil
local function animate()
	if animation then
		return
	end
	local t0 = os.clock()
	animation = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - t0
		rays.Rotation = (t * 10) % 360
		local breathe = 1 + math.sin(t * 3.5) * 0.03
		titleScale.Scale = breathe + (titleScale.Scale - breathe) * math.max(1 - dt * 9, 0)
		-- Les médailles Legend scintillent doucement
		for _, card in cards do
			local level = tonumber(card.medal.level.Text) or 0
			if level >= Mastery.MaxLevel then
				card.medal.gradient.Rotation = 90 + math.sin(t * 2) * 35
			end
		end
	end)
end

local function setOpen(open: boolean)
	if open == windowOpen then
		return
	end
	windowOpen = open
	panel.Visible = open
	UIController.SetStatsHidden(open, "Mastery")
	MinigameController.SetGameplayLocked(open, "Mastery")
	if open then
		unseenLevelUp = false
		layout()
		render()
		list.CanvasPosition = Vector2.zero
		animate()
		panelScale.Scale = 0.45
		panel.Rotation = 6
		TweenService:Create(panelScale, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
		TweenService:Create(panel, TweenInfo.new(0.46, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Rotation = 0,
		}):Play()
		titleScale.Scale = 1.6
		-- Les cartes arrivent l'une après l'autre
		for index, exerciseId in ORDER do
			local card = cards[exerciseId]
			local scale = card.frame:FindFirstChildOfClass("UIScale") :: UIScale
			scale.Scale = 0.6
			task.delay(0.08 + index * 0.05, function()
				TweenService:Create(scale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1,
				}):Play()
			end)
		end
	elseif animation then
		animation:Disconnect()
		animation = nil
	end
end

local function buildCard(exerciseId: string, order: number): Card
	local frame = Ui.create("Frame", {
		Name = exerciseId,
		Size = UDim2.new(1, -20, 0, 104),
		BackgroundColor3 = CARD,
		LayoutOrder = order,
		Parent = list,
	}, {
		Ui.corner(UDim.new(0, 14)),
		Ui.stroke(Ui.Ink, 2.5),
		Ui.create("UIScale", {}),
	})
	-- Reflet en haut de la carte (style bonbon)
	Ui.create("Frame", {
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0.42, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		Parent = frame,
	}, { Ui.corner(UDim.new(0, 12)) })
	local m = medal(frame, 74, exerciseId, 3)
	m.frame.AnchorPoint = Vector2.new(0, 0.5)
	m.frame.Position = UDim2.new(0, 12, 0.5, -4)

	local name = Ui.label({
		Name = "Name",
		Position = UDim2.fromOffset(100, 10),
		Size = UDim2.new(1, -214, 0, 26),
		Text = Texts.Get(`Exercise.{exerciseId}`),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.outline(name, 2)
	local bonus = Ui.label({
		Name = "Bonus",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(104, 28),
		BackgroundTransparency = 0,
		BackgroundColor3 = GREEN,
		TextStrokeTransparency = 1,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.corner(UDim.new(1, 0)).Parent = bonus
	Ui.stroke(Ui.Ink, 2).Parent = bonus
	Ui.create("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 3),
		PaddingBottom = UDim.new(0, 3),
		Parent = bonus,
	})
	Ui.outline(bonus, 1.5)

	local content = Ui.create("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(100, 38),
		Size = UDim2.new(1, -112, 1, -42),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = frame,
	})
	local rank = Ui.label({
		Name = "Rank",
		Size = UDim2.new(1, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = content,
	})
	Ui.outline(rank, 1.5)
	local track = Ui.create("Frame", {
		Name = "Track",
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundColor3 = Color3.fromRGB(18, 12, 32),
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = content,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Ui.Ink, 2) })
	local fill = Ui.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = GREEN,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = track,
	}, {
		Ui.corner(UDim.new(1, 0)),
		Ui.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170)),
		}),
	})
	local xp = Ui.label({
		Name = "Xp",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = track,
	})
	Ui.outline(xp, 1.5)
	local nextLine = Ui.label({
		Name = "Next",
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(205, 198, 230),
		TextStrokeTransparency = 1,
		ZIndex = 3,
		Parent = content,
	})
	local locked = Ui.label({
		Name = "Locked",
		Position = UDim2.fromOffset(100, 42),
		Size = UDim2.new(1, -112, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(170, 165, 190),
		TextWrapped = true,
		Visible = false,
		ZIndex = 3,
		Parent = frame,
	})
	return {
		frame = frame,
		medal = m,
		name = name,
		rank = rank,
		fill = fill,
		xp = xp,
		nextLine = nextLine,
		bonus = bonus,
		locked = locked,
		content = content,
	}
end

local function buildWindow()
	gui = Ui.create("ScreenGui", { Name = "Mastery", ResetOnSpawn = false, DisplayOrder = 1 })
	panel = Ui.create("Frame", {
		Name = "MasteryPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT),
		BackgroundColor3 = PANEL,
		Visible = false,
		Parent = gui,
	}, {
		Ui.corner(UDim.new(0, 20)),
		Ui.create("UIStroke", { Color = Color3.fromRGB(255, 196, 40), Thickness = 4 }),
	})
	panelScale = Ui.create("UIScale", { Parent = panel })

	-- Fond : dégradé violet et rayons dorés qui tournent derrière le titre (dans les coins ronds)
	local back = Ui.create("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = panel,
	}, {
		Ui.corner(UDim.new(0, 20)),
		Ui.gradient(Color3.fromRGB(90, 45, 150), Color3.fromRGB(18, 10, 32)),
	})
	rays = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.06),
		Size = UDim2.fromOffset(1400, 1400),
		BackgroundTransparency = 1,
		Parent = back,
	})
	for index = 0, 11 do
		Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, 110),
			Rotation = index * 15,
			BackgroundColor3 = Color3.fromRGB(255, 196, 40),
			BackgroundTransparency = 0.87,
			BorderSizePixel = 0,
			Parent = rays,
		})
	end

	titleLabel = Ui.label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Text = Texts.Get("Mastery.Window.Title"),
		TextColor3 = Color3.fromRGB(255, 214, 60),
		Rotation = -2,
		ZIndex = 2,
		Parent = panel,
	})
	Ui.outline(titleLabel, 4)
	titleScale = Ui.create("UIScale", { Parent = titleLabel })
	local subtitle = Ui.label({
		Name = "Subtitle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 72),
		Size = UDim2.new(0.86, 0, 0, 38),
		Text = Texts.Get("Mastery.Window.Subtitle"),
		TextWrapped = true,
		ZIndex = 2,
		Parent = panel,
	})
	Ui.outline(subtitle, 2)
	local close = Ui.closeButton({ Parent = panel })
	Ui.onBack(close, function()
		setOpen(false)
	end)

	list = Ui.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Color3.fromRGB(255, 196, 40),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 2,
		Parent = panel,
	}, {
		Ui.create("UIListLayout", {
			Padding = UDim.new(0, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Ui.create("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10) }),
	})
	for index, exerciseId in ORDER do
		cards[exerciseId] = buildCard(exerciseId, index)
	end

	footer = Ui.label({
		Name = "Footer",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -26),
		Size = UDim2.new(0.9, 0, 0, 22),
		TextColor3 = Color3.fromRGB(255, 214, 60),
		ZIndex = 2,
		Parent = panel,
	})
	Ui.outline(footer, 2)
	local tip = Ui.label({
		Name = "Tip",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(0.9, 0, 0, 18),
		Text = Texts.Get("Mastery.Window.Tip"),
		TextColor3 = Color3.fromRGB(205, 198, 230),
		TextStrokeTransparency = 1,
		ZIndex = 2,
		Parent = panel,
	})
	tip.TextTransparency = 0.1
	Ui.markModal(panel, close)
	gui.Parent = player:WaitForChild("PlayerGui")
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if windowOpen then
			layout()
		end
	end)
end

function MasteryController.Open()
	setOpen(true)
end

-- Pastille de la case du menu : une montée de niveau pas encore vue dans la fenêtre
function MasteryController.HasNews(): boolean
	return unseenLevelUp
end

-- ------------------------------------------------------------------ montée de niveau

local pendingUps: { any } = {}
local endAnimating = false

local function celebrate(info: any)
	local level = tonumber(info.level) or 0
	local rank = Mastery.Ranks[level]
	if not rank then
		return
	end
	SoundController.Play("StageUp")
	local exerciseName = Texts.Get(`Exercise.{info.exercise}`)
	local subtitle = Texts.Get("Mastery.UpSubtitle", { exercise = exerciseName, bonus = percent(info.bonus or 0) })
	if info.allTitle then
		subtitle = Texts.Get("Mastery.UpAll", { title = Texts.Get(`Nick.Title.{Mastery.AllTitle}`) })
	elseif typeof(info.title) == "string" then
		subtitle = Texts.Get("Mastery.UpNewTitle", { title = Texts.Get(`Nick.Title.{info.title}`) })
	end
	ShopArt.Celebrate({
		color = rank.color,
		icon = Texts.Get(`Mastery.Icon.{info.exercise}`),
		title = Texts.Get("Mastery.UpTitle", { rank = string.upper(rankName(level)) }),
		subtitle = subtitle,
		glyphs = { "⭐", "💪", "✨" },
		duration = 3.2,
	})
end

local function flushUps()
	if endAnimating then
		return
	end
	local queued = pendingUps
	pendingUps = {}
	for index, info in queued do
		task.delay((index - 1) * 3.4, celebrate, info)
	end
end

local function onLevelUp(info: any)
	if typeof(info) ~= "table" or typeof(info.exercise) ~= "string" then
		return
	end
	unseenLevelUp = true
	table.insert(pendingUps, info)
	-- Pas d'écran de fin de série (série arrêtée) : la célébration part d'elle-même un peu après
	task.delay(Mastery.LevelUpDelay + 0.4, flushUps)
end

-- ------------------------------------------------------------------ barre de fin de série

type EndBar = {
	frame: Frame,
	medal: Medal,
	label: TextLabel,
	gain: TextLabel,
	fill: Frame,
	flash: Frame,
}
local endBar: EndBar? = nil
local endToken = 0

-- Construit la barre dans l'écran de fin de série (MinigameController) ; cachée tant qu'aucune série ne la montre
function MasteryController.MountEndBar(parent: Frame, position: UDim2, size: UDim2)
	local frame = Ui.create("Frame", {
		Name = "MasteryBar",
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})
	local m = medal(frame, 40, ORDER[1], 3)
	m.frame.AnchorPoint = Vector2.new(0, 0.5)
	m.frame.Position = UDim2.fromScale(0, 0.5)
	local label = Ui.label({
		Position = UDim2.fromOffset(50, 0),
		Size = UDim2.new(1, -140, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.outline(label, 1.5)
	local gain = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(86, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Color3.fromRGB(255, 214, 60),
		ZIndex = 3,
		Parent = frame,
	})
	Ui.outline(gain, 1.5)
	local track = Ui.create("Frame", {
		Position = UDim2.fromOffset(50, 24),
		Size = UDim2.new(1, -50, 0, 16),
		BackgroundColor3 = Color3.fromRGB(12, 8, 24),
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = frame,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Ui.Ink, 2) })
	local fill = Ui.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = track,
	}, {
		Ui.corner(UDim.new(1, 0)),
		Ui.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170)),
		}),
	})
	local flash = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = track,
	}, { Ui.corner(UDim.new(1, 0)) })
	endBar = { frame = frame, medal = m, label = label, gain = gain, fill = fill, flash = flash }
end

local function setEndBar(bar: EndBar, exerciseId: string, xp: number)
	local level, fraction = progressOf(xp)
	paintMedal(bar.medal, level)
	bar.label.Text =
		Texts.Get("Mastery.EndBar", { exercise = Texts.Get(`Exercise.{exerciseId}`), rank = rankName(level) })
	bar.label.TextColor3 = if level > 0 then Ui.shade(rankColor(level), 1.3) else Color3.new(1, 1, 1)
	bar.fill.Size = UDim2.fromScale(fraction, 1)
	bar.fill.BackgroundColor3 = if level > 0 then rankColor(level) else Color3.fromRGB(160, 150, 190)
	return level
end

-- Montre l'XP gagné pendant la série : la barre défile de `from` à `to` (nil = cacher la barre)
function MasteryController.ShowEnd(summary: any?)
	local bar = endBar
	if not bar then
		return
	end
	endToken += 1
	local token = endToken
	if typeof(summary) ~= "table" or typeof(summary.exercise) ~= "string" then
		bar.frame.Visible = false
		endAnimating = false
		return
	end
	local exerciseId = summary.exercise
	local from = tonumber(summary.from) or 0
	local to = tonumber(summary.to) or from
	bar.frame.Visible = true
	-- L'icône de la médaille est celle de la machine jouée
	for _, child in bar.medal.frame:GetChildren() do
		if child:IsA("TextLabel") and child ~= bar.medal.level then
			child.Text = Texts.Get(`Mastery.Icon.{exerciseId}`)
		end
	end
	bar.gain.Text = Texts.Get("Mastery.EndGain", { xp = Format.Short(math.max(0, math.floor(to - from))) })
	local shownLevel = setEndBar(bar, exerciseId, from)
	if to <= from then
		endAnimating = false
		flushUps()
		return
	end
	endAnimating = true
	local duration = math.clamp((to - from) / 60, 0.7, 1.6)
	local start = os.clock() + 0.35
	local connection
	connection = RunService.Heartbeat:Connect(function()
		if token ~= endToken or not bar.frame.Parent then
			connection:Disconnect()
			return
		end
		local u = math.clamp((os.clock() - start) / duration, 0, 1)
		local eased = 1 - (1 - u) ^ 3
		local level = setEndBar(bar, exerciseId, from + (to - from) * eased)
		if level > shownLevel then
			shownLevel = level
			-- Passage d'un niveau : la médaille saute et la barre clignote
			bar.medal.scale.Scale = 1.5
			TweenService:Create(bar.medal.scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			}):Play()
			bar.flash.BackgroundTransparency = 0.1
			TweenService:Create(bar.flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		end
		if u >= 1 then
			connection:Disconnect()
			endAnimating = false
			task.delay(Mastery.LevelUpDelay, flushUps)
		end
	end)
end

-- ------------------------------------------------------------------ aura sur la machine

type Aura = {
	model: Model,
	segments: { BasePart },
	emitters: { ParticleEmitter },
	light: PointLight,
	center: Vector3,
	radius: number,
	started: number,
	targets: { [BasePart]: number }, -- transparence de chaque pièce une fois apparue
	brightness: number,
	crackle: boolean, -- Legend : la lumière crépite
	endedAt: number?, -- disparition en cours depuis cet instant
}
-- Auras vivantes, et celles qui s'effacent (fondus calculés à chaque image : pas de Tween, qui s'arrête quand
-- l'écran n'est pas redessiné)
local auras: { [Player]: Aura } = {}
local fading: { Aura } = {}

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

-- Particules qui montent de l'anneau (le disque est couché : sa face « Right » regarde le ciel)
local function emitter(props: { [string]: any }): ParticleEmitter
	local base = {
		LightInfluence = 0,
		LightEmission = 1,
		EmissionDirection = Enum.NormalId.Right,
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		ShapePartial = 0.75, -- seulement près du bord : un anneau, pas un disque plein
	}
	for key, value in props do
		base[key] = value
	end
	return Ui.create("ParticleEmitter", base)
end

local function removeAura(who: Player)
	local aura = auras[who]
	if not aura then
		return
	end
	auras[who] = nil
	for _, item in aura.emitters do
		item.Enabled = false
	end
	aura.endedAt = os.clock()
	table.insert(fading, aura)
end

local function addAura(who: Player, anchor: BasePart, level: number)
	removeAura(who)
	local rank = Mastery.Ranks[level]
	local camera = workspace.CurrentCamera
	if not rank or (camera and (camera.CFrame.Position - anchor.Position).Magnitude > AURA_DISTANCE) then
		return
	end
	local cfg = Mastery.Aura
	local groundY = Ground.Height(anchor.Position) or (anchor.Position.Y - anchor.Size.Y / 2)
	local center = Vector3.new(anchor.Position.X, groundY + 0.06, anchor.Position.Z)
	local radius = cfg.RingRadius
	local model = Instance.new("Model")
	model.Name = "MasteryAura"
	model:SetAttribute("ActivityProps", true) -- Ground l'ignore (ce n'est pas du sol)

	-- Anneau en segments : il tourne doucement ; un segment sur deux plus clair
	local segments = {}
	local count = 20
	local length = 2 * math.pi * radius / count * 0.72
	for index = 1, count do
		local part = quietPart({
			Name = "Segment",
			Size = Vector3.new(0.32, 0.08, length),
			Color = if index % 2 == 0 then rank.glow else rank.color,
			Transparency = 1,
		})
		part.Parent = model
		table.insert(segments, part)
	end
	-- Lueur au sol au centre et source des particules
	local disc = quietPart({
		Name = "Glow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, radius * 2, radius * 2),
		CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2),
		Color = rank.color,
		Transparency = 1,
	})
	disc.Parent = model
	table.insert(segments, disc)
	disc:SetAttribute("TargetTransparency", 0.86)

	local level01 = (level - 1) / math.max(1, Mastery.MaxLevel - 1)
	local emitters = {}
	table.insert(
		emitters,
		emitter({
			Name = "Sparkles",
			Texture = SPARKLE,
			Color = ColorSequence.new(rank.glow, rank.color),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5 + level01 * 0.5),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Transparency = NumberSequence.new(0.1, 1),
			Lifetime = NumberRange.new(1, 1.8),
			Rate = cfg.SparkRate[1] + (cfg.SparkRate[2] - cfg.SparkRate[1]) * level01,
			Speed = NumberRange.new(2, 4 + level01 * 3),
			SpreadAngle = Vector2.new(20, 20),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-120, 120),
			Parent = disc,
		})
	)
	if level >= cfg.FlamesLevel then
		table.insert(
			emitters,
			emitter({
				Name = "Flames",
				Texture = FIRE,
				Color = ColorSequence.new(rank.glow, rank.color),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1.1),
					NumberSequenceKeypoint.new(1, 0.2),
				}),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.2, 0.35),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Lifetime = NumberRange.new(0.5, 0.8),
				Rate = 14,
				Speed = NumberRange.new(3, 5),
				SpreadAngle = Vector2.new(6, 6),
				Parent = disc,
			})
		)
	end
	if level >= cfg.BoltsLevel then
		table.insert(
			emitters,
			emitter({
				Name = "Bolts",
				Texture = SPARK,
				Color = ColorSequence.new(Color3.new(1, 1, 1), rank.glow),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1.6),
					NumberSequenceKeypoint.new(1, 0),
				}),
				Transparency = NumberSequence.new(0, 1),
				Lifetime = NumberRange.new(0.25, 0.4),
				Rate = 9,
				Speed = NumberRange.new(10, 16),
				SpreadAngle = Vector2.new(35, 35),
				Parent = disc,
			})
		)
	end
	local light = Ui.create("PointLight", {
		Color = rank.color,
		Brightness = 0,
		Range = 9 + level01 * 6,
		Shadows = false,
		Parent = disc,
	})
	model.Parent = workspace
	local targets = {}
	for _, part in segments do
		targets[part] = part:GetAttribute("TargetTransparency") or 0.15
	end
	auras[who] = {
		targets = targets,
		brightness = 1.2 + level01 * 1.3,
		crackle = level >= cfg.BoltsLevel,
		model = model,
		segments = segments,
		emitters = emitters,
		light = light,
		center = center,
		radius = radius,
		started = os.clock(),
	}
end

-- Apparition (0 → 1) ou disparition (1 → 0) : transparence des pièces et lumière
local function applyFade(aura: Aura, shown: number, t: number)
	for part, target in aura.targets do
		part.Transparency = 1 - (1 - target) * shown
	end
	local flicker = if aura.crackle then 0.75 + 0.5 * math.abs(math.sin(t * 23) * math.sin(t * 7.3)) else 1
	aura.light.Brightness = aura.brightness * shown * flicker
end

-- L'anneau tourne et respire ; à Legend, la lumière crépite
local function stepAuras()
	local t = os.clock()
	local fade = Mastery.Aura.Fade
	for index = #fading, 1, -1 do
		local aura = fading[index]
		local gone = (t - (aura.endedAt or t)) / fade
		applyFade(aura, math.clamp(1 - gone, 0, 1), t)
		-- Les dernières étincelles finissent leur vie avant la suppression
		if gone > 1 + 2 / fade then
			aura.model:Destroy()
			table.remove(fading, index)
		end
	end
	for _, aura in auras do
		applyFade(aura, math.clamp((t - aura.started) / fade, 0, 1), t)
		local spin = (t - aura.started) * 0.6
		local count = #aura.segments - 1
		local breathe = aura.radius * (1 + math.sin(t * 2.2) * 0.03)
		for index = 1, count do
			local angle = spin + (index - 1) / count * 2 * math.pi
			local offset = Vector3.new(math.cos(angle) * breathe, 0, math.sin(angle) * breathe)
			aura.segments[index].CFrame = CFrame.lookAt(aura.center + offset, aura.center)
				* CFrame.Angles(0, math.pi / 2, 0)
		end
	end
end

local function onActivity(update: any)
	if typeof(update) ~= "table" or typeof(update.player) ~= "Instance" or not update.player:IsA("Player") then
		return
	end
	local who = update.player :: Player
	if update.state == "Started" and update.kind == "Exercise" and typeof(update.id) == "string" then
		local level = who:GetAttribute(`Mastery{update.id}`)
		local anchor = update.anchor
		if typeof(level) == "number" and level > 0 and typeof(anchor) == "Instance" and anchor:IsA("BasePart") then
			addAura(who, anchor, level)
		end
	elseif update.state == "Ended" then
		removeAura(who)
	end
end

-- ------------------------------------------------------------------ démarrage

function MasteryController.Init(controllers)
	UIController = controllers.UIController
	MinigameController = controllers.MinigameController
	SoundController = controllers.SoundController
end

function MasteryController.Start()
	buildWindow()
	Remotes.MasteryState.OnClientEvent:Connect(function(state)
		if typeof(state) ~= "table" then
			return
		end
		for exerciseId, xp in state do
			if typeof(exerciseId) == "string" and typeof(xp) == "number" then
				xpById[exerciseId] = xp
			end
		end
		if windowOpen then
			render()
		end
	end)
	Remotes.StatsChanged.OnClientEvent:Connect(function(stats)
		if typeof(stats) == "table" and typeof(stats.Stage) == "number" then
			stage = stats.Stage
			if windowOpen then
				render()
			end
		end
	end)
	Remotes.MasteryUp.OnClientEvent:Connect(onLevelUp)
	Remotes.Activity.OnClientEvent:Connect(onActivity)
	RunService.Heartbeat:Connect(stepAuras)
	Players.PlayerRemoving:Connect(removeAura)
	-- Studio seulement : LocalPlayer.MasteryDev ouvre ou ferme la fenêtre, ou joue une montée de niveau
	-- (`:Fire("Open")`, `:Fire("Close")`, `:Fire("LevelUp", { exercise = "Curl", level = 5, bonus = 0.1 })`)
	if RunService:IsStudio() then
		local dev = Instance.new("BindableEvent")
		dev.Name = "MasteryDev"
		dev.Event:Connect(function(action, value)
			if action == "Open" then
				setOpen(true)
			elseif action == "Close" then
				setOpen(false)
			elseif action == "LevelUp" then
				celebrate(value)
			end
		end)
		dev.Parent = player
	end
end

return MasteryController
