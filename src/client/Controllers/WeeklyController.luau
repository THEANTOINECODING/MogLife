-- Récompenses de la semaine côté client (D67, D96, fenêtre « miniature YouTube » en D103) : la fenêtre s'ouvre d'elle-même à chaque arrivée dans le jeu
-- (une fois le joueur libre : pas pendant le tutoriel, le créateur de personnage ou une scène) : les 3 défis de la
-- semaine (progression, Cash, bouton Réclamer), le bonus des 3 défis (trophée), le coffre de la semaine (7 jours) et
-- le compte à rebours jusqu'aux prochains défis. Case « Rewards » dans le menu (D124), avec une pastille rouge quand
-- une récompense attend.
-- Onglet « TODAY » (D139) : les 3 quêtes du jour, le bonus des 3 quêtes (aliment boost en réserve) et le calendrier
-- de 30 cases (un jour joué = une case, rien n'est perdu). La fenêtre s'ouvre sur l'onglet où une récompense attend.
-- Le serveur décide de tout (WeeklyService, DailyService) ; le client n'envoie que « réclamer ».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Daily = require(ReplicatedStorage.Shared.Config.Daily)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ChestArt = require(script.Parent.Parent.ChestArt)
local ShopArt = require(script.Parent.Parent.ShopArt)
local Ui = require(script.Parent.Parent.Ui)

local WEEKLY_UI = Balance.WeeklyWindow
local GOLD = Color3.fromRGB(255, 210, 60)
local GREEN = Color3.fromRGB(60, 170, 80)
local DIM = Color3.fromRGB(90, 90, 100)
local ROW = Color3.fromRGB(40, 35, 55)
local YELLOW = Color3.fromRGB(255, 230, 0)
local CLAIMED_CELL = Color3.fromRGB(35, 105, 55)
local SPECIAL_CELL = Color3.fromRGB(140, 60, 185)
local RED_DOT = Color3.fromRGB(235, 30, 40)
local TAB_HEIGHT = 40
local CELL_GAP = 4

local player = Players.LocalPlayer

local UIController
local MinigameController
local CreatorController
local CutsceneController
local SoundController

type Row = {
	frame: Frame,
	icon: TextLabel,
	label: TextLabel,
	fill: Frame,
	count: TextLabel,
	button: TextButton,
}

type Cell = {
	frame: Frame,
	stroke: UIStroke,
	scale: UIScale,
	day: TextLabel,
	icon: TextLabel,
	amount: TextLabel,
	check: TextLabel,
	special: boolean,
}

local state: any = nil
local receivedAt = 0
local gui: ScreenGui
local panel: Frame
local panelScale: UIScale
local rays: Frame
local titleLabel: TextLabel
local titleScale: UIScale
local timerLabel: TextLabel
local upToLabel: TextLabel
local goButton: TextButton
local goScale: UIScale
local stickers: { TextLabel } = {}
local header: Frame
local list: ScrollingFrame
local rows: { Row } = {}
local bonusLabel: TextLabel
local bonusButton: TextButton
local dayCells: { Frame } = {}
local chestLabel: TextLabel
local chestButton: TextButton
local footerLabel: TextLabel
local pulsing: { [TextButton]: UIScale } = {} -- boutons « réclamer » prêts : ils battent
local glowing: { [UIScale]: boolean } = {} -- cases du calendrier à réclamer : elles battent aussi
local animation: RBXScriptConnection? = nil

-- Onglet « TODAY » (D139)
local daily: any = nil
local dailyAt = 0
local tab = "Today"
local tabBar: Frame
local tabButtons: { [string]: TextButton } = {}
local tabDots: { [string]: Frame } = {}
local dailyList: ScrollingFrame
local dailyRows: { Row } = {}
local dailyBonusLabel: TextLabel
local dailyBonusButton: TextButton
local calendarCard: Frame
local calendarGrid: Frame
local calendarLayout: UIGridLayout
local calendarCells: { Cell } = {}
local calendarHeader: TextLabel
local calendarHint: TextLabel
local calendarButton: TextButton
local dailyFooter: TextLabel
local lastQuestButton: TextButton? = nil -- bouton de la dernière quête réclamée : la gerbe de billets en part

local WeeklyController = {}
local shownOnArrival = false
local tutorialActive = false

-- Fenêtre « miniature YouTube » (D103) : rayons jaunes qui tournent, gros titre jaune cerné de noir, autocollants,
-- gain total en énorme, défis en cartes, gros bouton rouge. Taille calculée sur la place réelle de l'écran ;
-- téléphone en paysage (peu de hauteur) : en-tête compact, la liste défile.
local MAX_WIDTH, MAX_HEIGHT = 560, 700
local function layoutWeekly()
	local area = gui.AbsoluteSize
	if area.X < 1 then
		return
	end
	local width = math.min(MAX_WIDTH, area.X - 20)
	local height = math.min(MAX_HEIGHT, area.Y - 16)
	panel.Size = UDim2.fromOffset(width, height)
	local compact = height < 500
	local headerHeight = if compact then 58 else 136
	header.Size = UDim2.new(1, 0, 0, headerHeight)
	titleLabel.AnchorPoint = if compact then Vector2.zero else Vector2.new(0.5, 0)
	titleLabel.Position = if compact then UDim2.fromOffset(14, 6) else UDim2.new(0.5, 0, 0, 12)
	titleLabel.Size = if compact then UDim2.new(0.5, -14, 0, 46) else UDim2.new(0.7, 0, 0, 58)
	upToLabel.AnchorPoint = if compact then Vector2.zero else Vector2.new(0.5, 0)
	upToLabel.Position = if compact then UDim2.new(0.5, 4, 0, 6) else UDim2.new(0.5, 0, 0, 74)
	upToLabel.Size = if compact then UDim2.new(0.5, -18, 0, 24) else UDim2.new(0.86, 0, 0, 30)
	timerLabel.AnchorPoint = if compact then Vector2.zero else Vector2.new(0.5, 0)
	timerLabel.Position = if compact then UDim2.new(0.5, 4, 0, 33) else UDim2.new(0.5, 0, 0, 108)
	timerLabel.Size = if compact then UDim2.new(0.5, -18, 0, 20) else UDim2.new(0.66, 0, 0, 22)
	for _, sticker in stickers do
		sticker.Visible = not compact
	end
	local goHeight = if compact then 44 else 56
	goButton.Size = UDim2.new(0.62, 0, 0, goHeight)
	local tabHeight = if compact then TAB_HEIGHT - 6 else TAB_HEIGHT
	tabBar.Position = UDim2.fromOffset(10, headerHeight + 2)
	tabBar.Size = UDim2.new(1, -20, 0, tabHeight)
	local top = headerHeight + tabHeight + 8
	for _, scroller in { list, dailyList } do
		scroller.Position = UDim2.fromOffset(0, top)
		scroller.Size = UDim2.new(1, 0, 1, -(top + goHeight + 22))
	end
	-- Calendrier : 10 colonnes (6 sur un écran étroit), cases carrées calculées sur la largeur de la carte
	local gridWidth = width - 40
	local columns = if gridWidth < 380 then 6 else 10
	local cellSize = math.floor((gridWidth - (columns - 1) * CELL_GAP) / columns)
	local rowCount = math.ceil(#calendarCells / columns)
	local gridHeight = rowCount * cellSize + (rowCount - 1) * CELL_GAP
	calendarLayout.CellSize = UDim2.fromOffset(cellSize, cellSize)
	calendarLayout.FillDirectionMaxCells = columns
	calendarGrid.Size = UDim2.fromOffset(gridWidth, gridHeight)
	calendarHint.Position = UDim2.fromOffset(12, 44 + gridHeight + 6)
	calendarCard.Size = UDim2.new(1, -20, 0, 44 + gridHeight + 6 + 38 + 6 + 46 + 10)
end

local function setButton(button: TextButton, text: string, enabled: boolean, color: Color3)
	button.Text = text
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.BackgroundColor3 = if enabled then color else DIM
	local scale = button:FindFirstChildOfClass("UIScale")
	pulsing[button] = if enabled then scale else nil
	if scale and not enabled then
		scale.Scale = 1
	end
end

-- Temps restant jusqu'aux prochains défis (ou aux prochaines quêtes du jour), d'après l'heure du serveur
local function remainingText(): string
	local today = tab == "Today"
	local source = if today then daily else state
	if not source then
		return ""
	end
	local now = source.now + (os.clock() - (if today then dailyAt else receivedAt))
	local seconds = math.max(source.endsAt - now, 0)
	local days = seconds // 86_400
	local hours = (seconds % 86_400) // 3_600
	local minutes = (seconds % 3_600) // 60
	local time = if days > 0
		then Texts.Get("Weekly.TimeDays", { days = days, hours = hours })
		else Texts.Get("Weekly.TimeHours", { hours = hours, minutes = minutes })
	return Texts.Get(if today then "Daily.ResetsIn" else "Weekly.ResetsIn", { time = time })
end

-- Tout ce qu'il reste à gagner cette semaine (défis, trophée, coffre) : le gros chiffre de l'en-tête
local function cashLeft(): number
	local total = 0
	for _, challenge in state.challenges do
		if not challenge.claimed then
			total += challenge.cash
		end
	end
	if not state.bonus.claimed then
		total += state.bonus.cash
	end
	if state.chest and not state.chest.opened then
		total += state.chest.cash or 0
	end
	return total
end

-- Cash encore à gagner aujourd'hui : quêtes pas réclamées et cases de Cash du calendrier en attente
local function dailyCashLeft(): number
	local total = 0
	for _, quest in daily.quests do
		if not quest.claimed then
			total += quest.cash
		end
	end
	local calendar = daily.calendar
	for offset, cell in calendar.cells do
		local day = calendar.base + offset
		if cell.kind == "Cash" and day > calendar.claimed and day <= calendar.played then
			total += cell.amount
		end
	end
	return total
end

-- Une récompense de la semaine attend-elle (défi fini, trophée, coffre du dimanche) ?
local function weeklyHasClaim(): boolean
	if not state then
		return false
	end
	for _, challenge in state.challenges do
		if not challenge.claimed and challenge.progress >= challenge.target then
			return true
		end
	end
	if state.bonus and state.bonus.ready and not state.bonus.claimed then
		return true
	end
	return state.chest ~= nil and state.chest.canOpen == true and not state.chest.opened
end

-- Une récompense du jour attend-elle (quête finie, bonus des 3 quêtes, case du calendrier) ?
local function dailyHasClaim(): boolean
	if not daily then
		return false
	end
	for _, quest in daily.quests do
		if not quest.claimed and quest.progress >= quest.target then
			return true
		end
	end
	return daily.bonus.ready == true or daily.calendar.pending > 0
end

local function questText(quest: any): string
	local args: { [string]: any } = { target = Format.Short(quest.target) }
	if quest.exercise then
		args.exercise = Texts.Get(`Exercise.{quest.exercise}`)
	end
	return Texts.Get(`Daily.Quest.{quest.id}`, args)
end

-- En-tête et onglets : titre, gain possible et compte à rebours de l'onglet ouvert, pastilles rouges
local function renderHeader()
	local today = tab == "Today"
	titleLabel.Text = Texts.Get(if today then "Daily.Headline" else "Weekly.Headline")
	timerLabel.Text = remainingText()
	if today then
		upToLabel.Text = if daily then Texts.Get("Daily.UpTo", { cash = Format.Short(dailyCashLeft()) }) else ""
	else
		upToLabel.Text = if state then Texts.Get("Weekly.UpTo", { cash = Format.Short(cashLeft()) }) else ""
	end
	for name, button in tabButtons do
		local active = name == tab
		button.BackgroundColor3 = if active then YELLOW else Color3.fromRGB(55, 40, 80)
		button.TextColor3 = if active then Color3.new(0, 0, 0) else Color3.fromRGB(220, 215, 235)
	end
	tabDots.Today.Visible = dailyHasClaim()
	tabDots.Week.Visible = weeklyHasClaim()
end

local function renderWeekly()
	if not state then
		return
	end
	for index, row in rows do
		local challenge = state.challenges[index]
		row.frame.Visible = challenge ~= nil
		if challenge then
			row.icon.Text = Texts.Get(`Weekly.Icon.{challenge.id}`)
			row.label.Text = Texts.Get(`Weekly.Challenge.{challenge.id}`, { target = challenge.target })
			row.fill.Size = UDim2.fromScale(math.clamp(challenge.progress / challenge.target, 0, 1), 1)
			row.fill.BackgroundColor3 = if challenge.progress >= challenge.target then GREEN else GOLD
			row.count.Text = Texts.Get("Weekly.Progress", { progress = challenge.progress, target = challenge.target })
			if challenge.claimed then
				setButton(row.button, Texts.Get("Weekly.Claimed"), false, GREEN)
			else
				local done = challenge.progress >= challenge.target
				local key = if done then "Weekly.Claim" else "Weekly.Reward"
				setButton(row.button, Texts.Get(key, { cash = Format.Short(challenge.cash) }), done, GREEN)
			end
		end
	end
	bonusLabel.Text = Texts.Get("Weekly.Bonus", { cash = Format.Short(state.bonus.cash) })
	if state.bonus.claimed then
		setButton(bonusButton, Texts.Get("Weekly.Claimed"), false, GOLD)
	else
		setButton(bonusButton, Texts.Get("Weekly.BonusClaim"), state.bonus.ready, GOLD)
	end
	local chest = state.chest
	for day, cell in dayCells do
		local done = chest.days[day] == true
		cell.BackgroundColor3 = if done then GREEN elseif day == state.day then Color3.fromRGB(80, 70, 110) else ROW
		local mark = cell:FindFirstChild("Mark") :: TextLabel
		mark.Text = if done then "✔" else Texts.Get(`Weekly.Day{day}`)
	end
	chestLabel.Text = if chest.todayDone
		then Texts.Get("Weekly.ChestToday", { days = chest.stamps })
		else Texts.Get("Weekly.ChestHint", { minutes = chest.minutes, days = chest.stamps })
	if chest.opened then
		setButton(chestButton, Texts.Get("Weekly.ChestOpened"), false, GOLD)
	elseif chest.canOpen then
		setButton(chestButton, Texts.Get("Weekly.ChestOpen", { cash = Format.Short(chest.cash) }), true, GOLD)
	else
		setButton(chestButton, Texts.Get("Weekly.ChestSunday"), false, GOLD)
	end
	footerLabel.Text = Texts.Get("Weekly.Footer", {
		trophies = state.trophies,
		wins = state.duels.wins,
		losses = state.duels.losses,
		draws = state.duels.draws,
	})
end

-- Une case du calendrier : réclamée (vert, coche), à réclamer (or, elle bat), la prochaine à remplir (contour
-- blanc), exclusive (violette cerclée d'or, avec un reflet), ou à venir
local function renderCell(cell: Cell, offset: number, info: any, calendar: any)
	local day = calendar.base + offset
	local claimed = day <= calendar.claimed
	local pending = not claimed and day <= calendar.played
	local nextUp = day == calendar.played + 1 and not calendar.playedToday
	cell.day.Text = tostring(offset)
	cell.icon.Text = Texts.Get(`Calendar.Cell{info.kind}`)
	cell.amount.Text = if info.kind == "Cash"
		then Format.Short(info.amount)
		elseif info.kind == "Boost" then Texts.Get("Boost.Count", { count = info.amount })
		else ""
	cell.frame.BackgroundColor3 = if claimed
		then CLAIMED_CELL
		elseif pending then GOLD
		elseif cell.special then SPECIAL_CELL
		else ROW
	cell.icon.TextTransparency = if claimed then 0.55 else 0
	cell.amount.TextTransparency = if claimed then 0.55 else 0
	cell.day.TextColor3 = if pending then Color3.new(0, 0, 0) else Color3.fromRGB(200, 195, 220)
	cell.check.Visible = claimed
	local highlight = nextUp or pending
	cell.stroke.Color = if highlight or not cell.special then Color3.new(1, 1, 1) else YELLOW
	cell.stroke.Thickness = if highlight or cell.special then 2 else 1
	cell.stroke.Transparency = if highlight then 0 elseif cell.special then 0.1 else 0.7
	glowing[cell.scale] = if pending then true else nil
	if not pending then
		cell.scale.Scale = 1
	end
end

local function renderDaily()
	if not daily then
		return
	end
	for index, row in dailyRows do
		local quest = daily.quests[index]
		row.frame.Visible = quest ~= nil
		if quest then
			local done = quest.progress >= quest.target
			row.icon.Text = Texts.Get(`Daily.Icon.{quest.id}`)
			row.label.Text = questText(quest)
			row.fill.Size = UDim2.fromScale(math.clamp(quest.progress / quest.target, 0, 1), 1)
			row.fill.BackgroundColor3 = if done then GREEN else GOLD
			row.count.Text = Texts.Get("Weekly.Progress", {
				progress = Format.Short(quest.progress),
				target = Format.Short(quest.target),
			})
			if quest.claimed then
				setButton(row.button, Texts.Get("Weekly.Claimed"), false, GREEN)
			else
				local key = if done then "Weekly.Claim" else "Weekly.Reward"
				setButton(row.button, Texts.Get(key, { cash = Format.Short(quest.cash) }), done, GREEN)
			end
		end
	end
	local bonus = daily.bonus
	dailyBonusLabel.Text = Texts.Get("Daily.Bonus", { boost = Texts.Get(`Boost.{bonus.boost}`), count = bonus.count })
	if bonus.claimed then
		setButton(dailyBonusButton, Texts.Get("Weekly.Claimed"), false, GOLD)
	else
		setButton(dailyBonusButton, Texts.Get("Daily.BonusClaim"), bonus.ready == true, GOLD)
	end

	local calendar = daily.calendar
	calendarHeader.Text = Texts.Get("Calendar.Header", {
		filled = math.clamp(calendar.played - calendar.base, 0, #calendar.cells),
		total = #calendar.cells,
		cycle = calendar.cycle,
	})
	for offset, cell in calendarCells do
		local info = calendar.cells[offset]
		cell.frame.Visible = info ~= nil
		if info then
			renderCell(cell, offset, info, calendar)
		end
	end
	calendarHint.Text = if calendar.playedToday
		then Texts.Get("Calendar.Today")
		else Texts.Get("Calendar.Hint", { minutes = calendar.minutes })
	if calendar.pending > 0 then
		local text = if calendar.pending == 1
			then Texts.Get("Calendar.ClaimOne")
			else Texts.Get("Calendar.Claim", { count = calendar.pending })
		setButton(calendarButton, text, true, GOLD)
	elseif calendar.playedToday then
		setButton(calendarButton, Texts.Get("Calendar.Done"), false, GOLD)
	else
		setButton(calendarButton, Texts.Get("Calendar.Wait", { minutes = calendar.minutes }), false, GOLD)
	end
	dailyFooter.Text = Texts.Get("Calendar.Played", { days = calendar.played })
end

local function render()
	renderHeader()
	renderWeekly()
	renderDaily()
end

local function setTab(name: string)
	tab = name
	list.Visible = name == "Week"
	dailyList.Visible = name == "Today"
	list.CanvasPosition = Vector2.zero
	dailyList.CanvasPosition = Vector2.zero
	render()
	titleScale.Scale = 1.35 -- le titre claque à chaque changement d'onglet
end

-- Ce qui bouge pendant que la fenêtre est ouverte : rayons, titre et boutons qui battent, autocollants qui se
-- dandinent, cases du calendrier à réclamer (Heartbeat : continue même si l'image n'est pas redessinée)
local function animate()
	if animation then
		return
	end
	local t0 = os.clock()
	animation = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - t0
		rays.Rotation = (t * WEEKLY_UI.RaySpeed) % 360
		-- le titre claque à l'arrivée (grossi), puis respire
		local breathe = 1 + math.sin(t * 4) * 0.035
		titleScale.Scale = breathe + (titleScale.Scale - breathe) * math.max(1 - dt * 10, 0)
		goScale.Scale = 1 + math.max(math.sin(t * 5), 0) * 0.06
		for index, sticker in stickers do
			sticker.Rotation = (sticker:GetAttribute("Tilt") :: number) + math.sin(t * 3 + index * 2) * 6
		end
		for _, scale in pulsing do
			scale.Scale = 1 + math.max(math.sin(t * 6), 0) * 0.07
		end
		for scale in glowing do
			scale.Scale = 1 + math.max(math.sin(t * 6 + 1), 0) * 0.1
		end
	end)
end

local function setOpen(open: boolean)
	panel.Visible = open
	UIController.SetStatsHidden(open, "Weekly")
	MinigameController.SetGameplayLocked(open, "Weekly")
	if open then
		layoutWeekly()
		-- On ouvre sur l'onglet où une récompense attend (le jour d'abord)
		setTab(if not dailyHasClaim() and weeklyHasClaim() then "Week" else "Today")
		animate()
		-- Entrée : la carte jaillit en tournant un peu, le titre claque juste après
		panelScale.Scale = 0.4
		panel.Rotation = -8
		TweenService:Create(panelScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
		TweenService:Create(panel, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Rotation = 0,
		}):Play()
		titleLabel.Visible = false
		task.delay(0.3, function()
			titleLabel.Visible = true
			titleScale.Scale = 1.7
		end)
	elseif animation then
		animation:Disconnect()
		animation = nil
	end
end

-- Texte « miniature » : gros contour noir
local function shout(props: { [string]: any }, stroke: number?): TextLabel
	local label = Ui.label(props)
	label.TextStrokeTransparency = 1
	Ui.create("UIStroke", {
		Color = Color3.new(0, 0, 0),
		Thickness = stroke or 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
	return label
end

local function claimButton(parent: GuiObject, onClick: () -> ()): TextButton
	local button = Ui.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.new(0.3, 0, 0, 46),
		BackgroundColor3 = DIM,
		Parent = parent,
	})
	Ui.create("UIScale", { Parent = button })
	Ui.stroke(Color3.new(0, 0, 0), 2, 0.3).Parent = button
	button.Activated:Connect(function()
		if button.Active then
			onClick()
		end
	end)
	return button
end

-- Carte d'une ligne de la liste : icône ronde à gauche, contenu au milieu, bouton à droite
local function card(
	parent: Instance,
	order: number,
	height: number,
	color: Color3,
	iconText: string?
): (Frame, TextLabel)
	local frame = Ui.create("Frame", {
		Size = UDim2.new(1, -20, 0, height),
		BackgroundColor3 = color,
		LayoutOrder = order,
		Parent = parent,
	}, { Ui.corner(UDim.new(0, 12)), Ui.stroke(Color3.new(1, 1, 1), 2, 0.75) })
	local icon = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundTransparency = 0.6,
		BackgroundColor3 = Color3.new(0, 0, 0),
		Text = iconText or "",
		TextStrokeTransparency = 1,
		Parent = frame,
	})
	Ui.corner(UDim.new(1, 0)).Parent = icon
	Ui.create("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = icon,
	})
	return frame, icon
end

-- Ligne d'un défi ou d'une quête : icône, texte sur deux lignes, barre de progression, compteur, bouton
local function progressRow(parent: Instance, order: number, onClaim: (button: TextButton) -> ()): Row
	local frame, icon = card(parent, order, 70, ROW)
	local label = Ui.label({
		Position = UDim2.fromOffset(60, 4),
		Size = UDim2.new(0.7, -78, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true, -- deux lignes plutôt qu'un texte minuscule (téléphone, langues longues)
		Parent = frame,
	})
	Ui.create("UITextSizeConstraint", { MaxTextSize = 22, Parent = label })
	local bar = Ui.create("Frame", {
		Position = UDim2.fromOffset(60, 44),
		Size = UDim2.new(0.7, -134, 0, 16),
		BackgroundColor3 = Color3.fromRGB(20, 14, 30),
		Parent = frame,
	}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.new(0, 0, 0), 2, 0.2) })
	local fill = Ui.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = GOLD,
		Parent = bar,
	}, { Ui.corner(UDim.new(1, 0)), Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)) })
	local count = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.7, -68, 0, 52),
		Size = UDim2.fromOffset(50, 20),
		Font = Enum.Font.GothamBold,
		Parent = frame,
	})
	local button: TextButton
	button = claimButton(frame, function()
		onClaim(button)
	end)
	return { frame = frame, icon = icon, label = label, fill = fill, count = count, button = button }
end

-- Carte dorée « les 3 d'un coup » (trophée de la semaine, aliment du jour)
local function bonusCard(parent: Instance, order: number, iconText: string, onClaim: () -> ()): (TextLabel, TextButton)
	local bonus = card(parent, order, 64, Color3.new(1, 1, 1), iconText)
	Ui.gradient(Color3.fromRGB(240, 175, 30), Color3.fromRGB(140, 80, 10)).Parent = bonus
	local label = shout({
		Position = UDim2.fromOffset(60, 6),
		Size = UDim2.new(0.7, -78, 1, -12),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Parent = bonus,
	}, 2)
	return label, claimButton(bonus, onClaim)
end

local function scroller(): ScrollingFrame
	return Ui.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = YELLOW,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = panel,
	}, {
		Ui.create("UIListLayout", {
			Padding = UDim.new(0, 8),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Ui.create("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }),
	})
end

-- Barre d'onglets TODAY / THIS WEEK, chacun avec sa pastille rouge quand une récompense y attend
local function buildTabs()
	tabBar = Ui.create("Frame", { BackgroundTransparency = 1, Parent = panel }, {
		Ui.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for order, spec in { { "Today", "Daily.Tab.Today" }, { "Week", "Daily.Tab.Week" } } do
		local name = spec[1]
		local button = Ui.button({
			Size = UDim2.new(0.5, -4, 1, 0),
			LayoutOrder = order,
			Text = Texts.Get(spec[2]),
			TextStrokeTransparency = 1,
			Parent = tabBar,
		})
		local padding = button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding:Destroy()
		end
		Ui.create("UIPadding", {
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 6),
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
			Parent = button,
		})
		Ui.stroke(Color3.new(0, 0, 0), 3, 0).Parent = button
		local dot = Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = RED_DOT,
			Visible = false,
			ZIndex = 3,
			Parent = button,
		}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.new(1, 1, 1), 2, 0) })
		button.Activated:Connect(function()
			if tab ~= name then
				SoundController.Play("UiTap")
				setTab(name)
			end
		end)
		tabButtons[name] = button
		tabDots[name] = dot
	end
end

-- Calendrier de 30 cases : titre, cycle, grille, consigne et bouton « réclamer » (toutes les cases jouées d'un coup)
local function buildCalendar()
	calendarCard = Ui.create("Frame", {
		Size = UDim2.new(1, -20, 0, 300),
		BackgroundColor3 = Color3.new(1, 1, 1),
		LayoutOrder = 5,
		Parent = dailyList,
	}, {
		Ui.corner(UDim.new(0, 12)),
		Ui.stroke(YELLOW, 2, 0.35),
		Ui.gradient(Color3.fromRGB(75, 45, 120), Color3.fromRGB(32, 22, 52)),
	})
	shout({
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(0.5, -12, 0, 28),
		Text = Texts.Get("Calendar.Title"),
		TextColor3 = YELLOW,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = calendarCard,
	}, 2)
	calendarHeader = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 11),
		Size = UDim2.new(0.5, -12, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamBold,
		Parent = calendarCard,
	})
	calendarGrid = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 44),
		BackgroundTransparency = 1,
		Parent = calendarCard,
	})
	calendarLayout = Ui.create("UIGridLayout", {
		CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP),
		CellSize = UDim2.fromOffset(44, 44),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = calendarGrid,
	})
	for offset, entry in Daily.Calendar do
		local special = entry.style ~= nil
		local frame = Ui.create("Frame", {
			BackgroundColor3 = ROW,
			LayoutOrder = offset,
			Parent = calendarGrid,
		}, { Ui.corner(UDim.new(0.2, 0)) })
		local stroke = Ui.stroke(Color3.new(1, 1, 1), 1, 0.7)
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
		local cell: Cell = {
			frame = frame,
			stroke = stroke,
			scale = Ui.create("UIScale", { Parent = frame }),
			day = Ui.label({
				Position = UDim2.fromScale(0.08, 0.03),
				Size = UDim2.fromScale(0.5, 0.26),
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamBold,
				TextStrokeTransparency = 1,
				Parent = frame,
			}),
			icon = Ui.label({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, if special then 0.52 else 0.46),
				Size = if special then UDim2.fromScale(0.66, 0.58) else UDim2.fromScale(0.5, 0.42),
				TextStrokeTransparency = 1,
				Parent = frame,
			}),
			amount = Ui.label({
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.97),
				Size = UDim2.fromScale(0.92, 0.3),
				Font = Enum.Font.GothamBlack,
				TextStrokeTransparency = 0.2,
				Parent = frame,
			}),
			check = Ui.label({
				Size = UDim2.fromScale(1, 1),
				Text = "✔",
				TextColor3 = Color3.fromRGB(170, 255, 170),
				TextStrokeTransparency = 0.3,
				Visible = false,
				ZIndex = 3,
				Parent = frame,
			}),
			special = special,
		}
		Ui.create(
			"UIPadding",
			{ PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0), Parent = cell.check }
		)
		if special then
			ShopArt.shine(frame, 2.2 + offset % 3 * 0.4, 0.45)
		end
		calendarCells[offset] = cell
	end
	calendarHint = Ui.label({
		Size = UDim2.new(1, -24, 0, 38),
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(215, 215, 230),
		Parent = calendarCard,
	})
	Ui.create("UITextSizeConstraint", { MaxTextSize = 18, Parent = calendarHint })
	calendarButton = claimButton(calendarCard, function()
		Remotes.DailyClaim:FireServer("Calendar")
	end)
	calendarButton.AnchorPoint = Vector2.new(0.5, 1)
	calendarButton.Position = UDim2.new(0.5, 0, 1, -10)
	calendarButton.Size = UDim2.new(0.62, 0, 0, 46)
end

local function buildDaily()
	dailyList = scroller()
	dailyList.Visible = false
	for index = 1, 3 do
		dailyRows[index] = progressRow(dailyList, index, function(button)
			lastQuestButton = button
			Remotes.DailyClaim:FireServer("Quest", index)
		end)
	end
	dailyBonusLabel, dailyBonusButton = bonusCard(dailyList, 4, Texts.Get("Daily.Icon.Bonus"), function()
		Remotes.DailyClaim:FireServer("Bonus")
	end)
	buildCalendar()
	dailyFooter = Ui.label({
		Size = UDim2.new(1, -20, 0, 22),
		Font = Enum.Font.GothamMedium,
		LayoutOrder = 6,
		Parent = dailyList,
	})
end

local function buildGui()
	gui = Ui.create("ScreenGui", { Name = "Weekly", ResetOnSpawn = false, DisplayOrder = 1 })

	panel = Ui.create("Frame", {
		Name = "WeeklyPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT),
		BackgroundColor3 = Color3.fromRGB(30, 18, 50),
		Visible = false,
		Parent = gui,
	}, {
		Ui.corner(UDim.new(0, 20)),
		Ui.create("UIStroke", { Color = YELLOW, Thickness = 4 }),
	})
	panelScale = Ui.create("UIScale", { Parent = panel })

	-- Fond : rayons jaunes qui tournent derrière tout (CanvasGroup : ils restent dans les coins ronds)
	local back = Ui.create("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = panel,
	}, {
		Ui.corner(UDim.new(0, 20)),
		Ui.gradient(Color3.fromRGB(120, 40, 170), Color3.fromRGB(20, 10, 35)),
	})
	rays = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.1),
		Size = UDim2.fromOffset(1500, 1500),
		BackgroundTransparency = 1,
		Parent = back,
	})
	for index = 0, 11 do
		Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, 120),
			Rotation = index * 15,
			BackgroundColor3 = Color3.fromRGB(255, 220, 40),
			BackgroundTransparency = 0.84,
			BorderSizePixel = 0,
			Parent = rays,
		})
	end

	-- En-tête : titre, gain total, compte à rebours, autocollants
	header = Ui.create("Frame", { BackgroundTransparency = 1, Parent = panel })
	titleLabel = shout({
		Text = Texts.Get("Daily.Headline"),
		TextColor3 = YELLOW,
		Rotation = -3,
		Parent = header,
	}, 4)
	titleScale = Ui.create("UIScale", { Parent = titleLabel })
	upToLabel = shout({ TextColor3 = Color3.new(1, 1, 1), Parent = header })
	timerLabel = Ui.label({
		BackgroundColor3 = RED_DOT,
		BackgroundTransparency = 0,
		Font = Enum.Font.GothamBold,
		TextStrokeTransparency = 1,
		Parent = header,
	})
	Ui.corner(UDim.new(1, 0)).Parent = timerLabel
	Ui.create("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 2),
		Parent = timerLabel,
	})
	for index, spec in { { "Weekly.StickerLeft", -16, 0 }, { "Weekly.StickerRight", 14, 1 } } do
		local sticker = Ui.label({
			AnchorPoint = Vector2.new(spec[3], 0),
			Position = UDim2.new(spec[3], if spec[3] == 0 then 6 else -6, 0, 6),
			Size = UDim2.fromOffset(58, 58),
			Text = Texts.Get(spec[1]),
			TextStrokeTransparency = 1,
			Rotation = spec[2],
			Parent = header,
		})
		sticker:SetAttribute("Tilt", spec[2])
		stickers[index] = sticker
	end

	buildTabs()

	-- Onglet de la semaine (la liste défile si l'écran est petit)
	list = scroller()

	-- Les 3 défis
	for index = 1, 3 do
		rows[index] = progressRow(list, index, function()
			Remotes.WeeklyClaim:FireServer("Challenge", index)
		end)
	end

	-- Bonus des 3 défis : trophée + Cash
	bonusLabel, bonusButton = bonusCard(list, 4, Texts.Get("Weekly.Icon.Trophy"), function()
		Remotes.WeeklyClaim:FireServer("Bonus")
	end)

	-- Coffre de la semaine : 7 cases (lundi -> dimanche)
	local chest = card(list, 5, 100, ROW, Texts.Get("Weekly.Icon.Chest"))
	local days = Ui.create("Frame", {
		Position = UDim2.fromOffset(60, 8),
		Size = UDim2.new(0.7, -66, 0, 36),
		BackgroundTransparency = 1,
		Parent = chest,
	}, {
		Ui.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for day = 1, 7 do
		local cell = Ui.create("Frame", {
			Size = UDim2.new(1 / 7, -4, 1, 0),
			BackgroundColor3 = ROW,
			LayoutOrder = day,
			Parent = days,
		}, { Ui.corner(UDim.new(0, 8)), Ui.stroke(Color3.new(1, 1, 1), 1, 0.6) })
		Ui.label({
			Name = "Mark",
			Position = UDim2.fromScale(0.1, 0.15),
			Size = UDim2.fromScale(0.8, 0.7),
			Parent = cell,
		})
		dayCells[day] = cell
	end
	chestLabel = Ui.label({
		Position = UDim2.fromOffset(60, 50),
		Size = UDim2.new(0.7, -66, 0, 42),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(215, 215, 230),
		Parent = chest,
	})
	chestButton = claimButton(chest, function()
		Remotes.WeeklyClaim:FireServer("Chest")
	end)

	footerLabel = Ui.label({
		Size = UDim2.new(1, -20, 0, 22),
		Font = Enum.Font.GothamMedium,
		LayoutOrder = 6,
		Parent = list,
	})

	-- Onglet du jour (D139)
	buildDaily()

	-- Gros bouton rouge « LET'S GO! » : ferme la fenêtre
	goButton = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		BackgroundColor3 = RED_DOT,
		Text = Texts.Get("Weekly.Go"),
		TextStrokeTransparency = 0.2,
		Parent = panel,
	})
	Ui.create("UIStroke", {
		Color = Color3.new(1, 1, 1),
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = goButton,
	})
	-- La police n'a pas la flèche « ➜ » : elle laissait un blanc qui décalait le texte. Retirée une fois traduit (sans la
	-- flèche, la phrase anglaise n'est plus celle de la table : Roblox ne la traduirait pas toute seule)
	Texts.OnReady(function()
		goButton.Text = (string.gsub(Texts.Get("Weekly.Go"), "%s*➜", ""))
	end)
	goScale = Ui.create("UIScale", { Parent = goButton })
	Ui.markModal(panel, goButton)
	Ui.onBack(goButton, function()
		setOpen(false)
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutWeekly)
	layoutWeekly()
end

-- Ouverture du coffre (D84, refaite en D137) : un vrai coffre 3D tombe, tremble, le couvercle saute sur un tas d'or,
-- le gain défile sous des rayons, puis les billets s'envolent vers le compteur. Plus on a coché de jours, plus le coffre
-- est beau (bois, or, puis violet et pierres précieuses).
local function chestScene(cash: number, days: number)
	local tier = if days >= 6 then 3 elseif days >= 3 then 2 else 1
	local function text(value: number): string
		return Texts.Get("Weekly.ChestBurst", { cash = Format.Short(value) })
	end
	ShopArt.Celebrate({
		color = GOLD,
		build = ChestArt.Scene(tier),
		title = text(cash),
		count = function(progress: number)
			return text(math.floor(cash * progress))
		end,
		glyphs = { "💵", "💰", "✨" },
		onDone = function()
			UIController.FlyToCounter("Cash", 10)
		end,
	})
end

-- ------------------------------------------------------------------ récompenses du jour (D139)

type Step = { sound: string, options: ShopArt.CelebrateOptions }

-- Les grandes annonces l'une après l'autre (Cash, puis aliments, puis chaque objet exclusif), dans une file : une
-- annonce qui arrive pendant une autre (maîtrise, coffre, achat…) attend son tour au lieu d'être sautée
local queue: { Step } = {}
local queueRunning = false

local function playSteps(steps: { Step })
	for _, step in steps do
		table.insert(queue, step)
	end
	if queueRunning then
		return
	end
	queueRunning = true
	task.spawn(function()
		while #queue > 0 do
			while ShopArt.IsBusy() do
				task.wait(0.2)
			end
			local step = table.remove(queue, 1) :: Step
			local finished = false
			local after = step.options.onDone
			step.options.onDone = function()
				finished = true
				if after then
					after()
				end
			end
			SoundController.Play(step.sound)
			ShopArt.Celebrate(step.options)
			while not finished do
				task.wait(0.1)
			end
			task.wait(0.25)
		end
		queueRunning = false
	end)
end

local function cashStep(cash: number, subtitle: string): Step
	local function text(value: number): string
		return Texts.Get("Reward.Cash", { cash = Format.Short(value) })
	end
	return {
		sound = "Purchase",
		options = {
			color = GOLD,
			icon = Texts.Get("Calendar.CellCash"),
			title = text(cash),
			count = function(progress: number)
				return text(math.floor(cash * progress))
			end,
			subtitle = subtitle,
			glyphs = { "💵", "💰", "✨" },
			onDone = function()
				UIController.FlyToCounter("Cash", 10)
			end,
		},
	}
end

local function boostStep(boostId: string, count: number, subtitle: string): Step
	return {
		sound = "SnackPower",
		options = {
			color = Color3.fromRGB(120, 230, 90),
			icon = Texts.Get("Daily.Icon.Bonus"),
			title = Texts.Get("Reward.Boost", { count = count, boost = Texts.Get(`Boost.{boostId}`) }),
			subtitle = subtitle,
			glyphs = { "🥤", "✨", "⭐" },
		},
	}
end

local function styleStep(itemId: string): Step
	return {
		sound = "StageUp",
		options = {
			color = Color3.fromRGB(255, 120, 230),
			icon = Texts.Get("Calendar.CellStyle"),
			title = Texts.Get("Reward.Style", { item = Texts.Get(`Style.{itemId}`) }),
			subtitle = Texts.Get("Reward.StyleTip"),
			glyphs = { "🎁", "✨", "⭐" },
			duration = 3.2,
		},
	}
end

local function onDailyReward(reward: any)
	if typeof(reward) ~= "table" or typeof(reward.rewards) ~= "table" then
		return
	end
	if reward.kind == "Quest" then
		-- Petite récompense : gerbe de billets depuis le bouton, envol vers le compteur (pas de rideau)
		local cash = reward.rewards[1] and reward.rewards[1].amount or 0
		SoundController.Play("Purchase")
		local button = lastQuestButton
		if button and panel.Visible then
			local origin = button.AbsolutePosition + button.AbsoluteSize / 2 - gui.AbsolutePosition
			ShopArt.burst(gui, origin, { "💵", "✨" }, 14, 380, 50)
		end
		UIController.FlyToCounter("Cash", math.clamp(math.floor(cash / 20), 4, 10))
	elseif reward.kind == "Bonus" then
		local first = reward.rewards[1]
		if first and first.item then
			playSteps({ boostStep(first.item, first.amount, Texts.Get("Reward.FromBonus")) })
		end
	elseif reward.kind == "Calendar" then
		-- Toutes les cases réclamées d'un coup : le Cash additionné, les aliments regroupés, chaque exclusif à part
		local cash, boosts, styles, boxes = 0, {}, {}, 0
		local lastDay = 0
		for _, entry in reward.rewards do
			boxes += 1
			lastDay = entry.day or lastDay
			if entry.kind == "Cash" then
				cash += entry.amount
			elseif entry.kind == "Boost" and entry.item then
				boosts[entry.item] = (boosts[entry.item] or 0) + entry.amount
			elseif entry.kind == "Style" and entry.item then
				table.insert(styles, entry.item)
			end
		end
		local subtitle = if boxes == 1
			then Texts.Get("Reward.FromCalendar", { day = (lastDay - 1) % #Daily.Calendar + 1 })
			else Texts.Get("Reward.FromCalendarMany", { count = boxes })
		local steps: { Step } = {}
		if cash > 0 then
			table.insert(steps, cashStep(cash, subtitle))
		end
		for boostId, count in boosts do
			table.insert(steps, boostStep(boostId, count, subtitle))
		end
		for _, itemId in styles do -- l'exclusif en dernier : le clou du spectacle
			table.insert(steps, styleStep(itemId))
		end
		playSteps(steps)
	end
end

-- Case « Rewards » du menu (MenuController, D124) : rouvrir la fenêtre quand on veut
function WeeklyController.Open()
	if (state or daily) and not panel.Visible and not MinigameController.IsGameplayLocked() then
		setOpen(true)
	end
end

-- Une récompense attend-elle d'être réclamée (semaine ou jour) ? Pastille rouge de la case du menu
function WeeklyController.HasClaim(): boolean
	return weeklyHasClaim() or dailyHasClaim()
end

function WeeklyController.Init(controllers)
	UIController = controllers.UIController
	MinigameController = controllers.MinigameController
	CreatorController = controllers.CreatorController
	CutsceneController = controllers.CutsceneController
	SoundController = controllers.SoundController
end

-- À l'arrivée dans le jeu : la fenêtre s'ouvre dès que le joueur est libre (personnage là, rien d'autre à l'écran),
-- après un court instant pour voir la ville. Pas pendant le tutoriel (trop de choses d'un coup pour un nouveau).
local function openOnArrival()
	local freeSince: number? = nil
	local started = os.clock()
	while os.clock() - started < WEEKLY_UI.ArrivalGiveUp do
		task.wait(0.25)
		local character = player.Character
		local free = state ~= nil
			and not tutorialActive
			and character ~= nil
			and character:FindFirstChild("HumanoidRootPart") ~= nil
			and not CreatorController.IsOpen()
			and not CutsceneController.IsPlaying()
			and not MinigameController.IsGameplayLocked()
		if not free then
			freeSince = nil
		elseif not freeSince then
			freeSince = os.clock()
		elseif os.clock() - freeSince >= WEEKLY_UI.ArrivalDelay then
			setOpen(true)
			return
		end
	end
end

function WeeklyController.Start()
	buildGui()
	Remotes.Tutorial.OnClientEvent:Connect(function(tutorial)
		tutorialActive = tutorial ~= nil and not tutorial.done
	end)
	Remotes.WeeklyState.OnClientEvent:Connect(function(newState)
		if typeof(newState) ~= "table" then
			return
		end
		local wasOpened = state and state.chest and state.chest.opened
		state = newState
		receivedAt = os.clock()
		render()
		if not shownOnArrival then
			shownOnArrival = true
			task.spawn(openOnArrival)
		end
		-- Le coffre vient d'être ouvert : la scène d'ouverture
		if state.chest and state.chest.opened and wasOpened == false then
			chestScene(state.chest.cash or 0, tonumber(state.chest.stamps) or 0)
		end
	end)
	Remotes.DailyState.OnClientEvent:Connect(function(newState)
		if typeof(newState) ~= "table" or typeof(newState.calendar) ~= "table" then
			return
		end
		daily = newState
		dailyAt = os.clock()
		render()
	end)
	Remotes.DailyReward.OnClientEvent:Connect(onDailyReward)
	-- Compte à rebours
	task.spawn(function()
		while true do
			task.wait(1)
			if panel.Visible then
				timerLabel.Text = remainingText()
			end
		end
	end)
end

return WeeklyController
