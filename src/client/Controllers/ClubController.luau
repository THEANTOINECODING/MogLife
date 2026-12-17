-- Clubs de gym (D139, Config/Clubs.luau, ClubService) : fenêtre Club (menu), invitation, nom du club sous le surnom.
-- - Sans club : créer (nom, icône, couleur, coût) ou rejoindre avec un code ; classement de la semaine.
-- - Dans un club : emblème, nom et code à donner, coffre de la semaine (Mog du club, 3 paliers, chaque membre réclame
--   sa part), membres (chef, présents sur ce serveur), inviter les joueurs du serveur sans club, classement, quitter
--   (deux appuis).
-- - Invitation reçue : petite carte en haut de l'écran (Rejoindre / Non merci), qui disparaît seule.
-- - Nom du club sous le surnom de chaque joueur (attributs ClubName, ClubIcon, ClubColor posés par le serveur, nom
--   déjà filtré par Roblox).
-- Le client ne décide de rien : il envoie des demandes (Remotes.ClubAction) et affiche l'état reçu (ClubState).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Clubs = require(ReplicatedStorage.Shared.Config.Clubs)
local Stages = require(ReplicatedStorage.Shared.Config.Stages)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Format = require(ReplicatedStorage.Shared.Format)
local Look = require(ReplicatedStorage.Shared.Look)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShopArt = require(script.Parent.Parent.ShopArt)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local PANEL = Color3.fromRGB(20, 26, 44)
local CARD = Color3.fromRGB(36, 46, 74)
local ROW = Color3.fromRGB(48, 60, 94)
local ACCENT = Color3.fromRGB(70, 210, 170)
local GOLD = Color3.fromRGB(255, 205, 60)
local GREEN = Color3.fromRGB(70, 200, 95)
local GREY = Color3.fromRGB(90, 96, 120)
local RED = Color3.fromRGB(220, 70, 80)
local SOFT = Color3.fromRGB(190, 200, 230)
local MAX_WIDTH, MAX_HEIGHT = 520, 700

local UIController
local MinigameController

local ClubController = {}

local state: any = nil
local windowOpen = false
local gui: ScreenGui
local panel: Frame
local panelScale: UIScale
local list: ScrollingFrame
local titleLabel: TextLabel
local subtitleLabel: TextLabel

-- Sections fixes (les champs de saisie gardent leur texte quand l'état change)
local createCard: Frame
local nameBox: TextBox
local iconButtons: { TextButton } = {}
local colorButtons: { TextButton } = {}
local preview: Frame
local createButton: TextButton
local createLocked: TextLabel
local joinCard: Frame
local codeBox: TextBox
-- Sections refaites à chaque état
local clubCard: Frame
local chestCard: Frame
local membersCard: Frame
local inviteCard: Frame
local rankCard: Frame
local leaveButton: TextButton
local tipLabel: TextLabel

local chosenIcon = 1
local chosenColor = 1
local leaveArmedUntil = 0
local unseenInvite = false

-- ------------------------------------------------------------------ outils

local function text(key: string, args: { [string]: any }?): string
	return Texts.Get(key, args)
end

local function label(props: { [string]: any }): TextLabel
	local item = Ui.label(props)
	if props.Size == nil then
		item.Size = UDim2.new(1, 0, 0, 26)
	end
	return item
end

local function button(props: { [string]: any }): TextButton
	local item = Ui.button(props)
	Ui.juice(item)
	return item
end

-- Carte : fond arrondi, contenu empilé, hauteur automatique
local function card(name: string, order: number): Frame
	return Ui.create("Frame", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.new(1, -20, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = CARD,
		Parent = list,
	}, {
		Ui.corner(UDim.new(0, 16)),
		Ui.stroke(Color3.fromRGB(80, 100, 150), 2, 0.3),
		Ui.create("UIListLayout", {
			Padding = UDim.new(0, 8),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Ui.create("UIPadding", {
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 12),
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
		}),
	})
end

local function header(parent: Instance, key: string, order: number): TextLabel
	local item = label({
		Name = "Header",
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 30),
		Text = text(key),
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
	Ui.outline(item, 2)
	return item
end

-- Vide une carte refaite (garde sa mise en page)
local function clear(target: Frame)
	for _, child in target:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Emblème rond : icône sur la couleur du club
local function emblem(parent: Instance, size: number, icon: number, color: number, order: number?): Frame
	local disc = Ui.create("Frame", {
		Name = "Emblem",
		LayoutOrder = order or 0,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Clubs.Colors[color] or Clubs.Colors[1],
		Parent = parent,
	}, {
		Ui.corner(UDim.new(1, 0)),
		Ui.stroke(Color3.new(1, 1, 1), math.max(size / 24, 2)),
		Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 190)),
	})
	local glyph = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.66, 0.66),
		Text = Clubs.Icons[icon] or Clubs.Icons[1],
		TextStrokeTransparency = 1,
		Parent = disc,
	})
	glyph.AutoLocalize = false
	return disc
end

local function stageName(index: number): string
	local stage = Stages.List[index]
	return if stage then text(`Stage.{stage.id}`) else ""
end

local function timeLeft(ends: number): string
	local left = math.max(ends - workspace:GetServerTimeNow(), 0)
	local days = math.floor(left / 86400)
	local hours = math.floor(left % 86400 / 3600)
	local minutes = math.floor(left % 3600 / 60)
	local time = if days > 0
		then text("Weekly.TimeDays", { days = days, hours = hours })
		else text("Weekly.TimeHours", { hours = hours, minutes = minutes })
	return text("Club.ResetsIn", { time = time })
end

-- ------------------------------------------------------------------ rendu

local function paintPicker()
	for index, item in iconButtons do
		local stroke = item:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Transparency = if index == chosenIcon then 0 else 1
		item.BackgroundColor3 = if index == chosenIcon then Clubs.Colors[chosenColor] else ROW
	end
	for index, item in colorButtons do
		local stroke = item:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Transparency = if index == chosenColor then 0 else 0.7
		stroke.Thickness = if index == chosenColor then 4 else 2
	end
	preview.BackgroundColor3 = Clubs.Colors[chosenColor]
	local glyph = preview:FindFirstChildOfClass("TextLabel")
	if glyph then
		glyph.Text = Clubs.Icons[chosenIcon]
	end
end

local function renderCreate()
	local stage = state and state.stage or 1
	local cash = state and state.cash or 0
	local unlocked = stage >= Clubs.MinStage
	createLocked.Visible = not unlocked
	createLocked.Text = text("Club.CreateLocked", { stage = stageName(Clubs.MinStage) })
	createButton.Text = text("Club.CreateButton", { cost = Format.Short(Clubs.CreateCost) })
	local affordable = unlocked and cash >= Clubs.CreateCost
	createButton.BackgroundColor3 = if affordable then GREEN else GREY
	createButton.AutoButtonColor = affordable
end

local function renderClub(club: any)
	clear(clubCard)
	local top = Ui.create("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 92),
		BackgroundTransparency = 1,
		Parent = clubCard,
	})
	local disc = emblem(top, 84, club.icon, club.color)
	disc.Position = UDim2.fromOffset(0, 4)
	local nameLabel = label({
		Position = UDim2.fromOffset(98, 6),
		Size = UDim2.new(1, -98, 0, 40),
		Text = club.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = top,
	})
	nameLabel.AutoLocalize = false
	Ui.outline(nameLabel, 3)
	label({
		Position = UDim2.fromOffset(98, 50),
		Size = UDim2.new(1, -98, 0, 26),
		Text = text("Club.Members", { count = #club.members, max = club.max }),
		TextColor3 = SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = top,
	})
	-- Code du club, en gros : à dicter à un ami
	local codeRow = Ui.create("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = Color3.fromRGB(16, 20, 36),
		Parent = clubCard,
	}, { Ui.corner(UDim.new(0, 12)), Ui.stroke(ACCENT, 2, 0.2) })
	local code = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 0, 32),
		Text = text("Club.Code", { code = club.code }),
		TextColor3 = ACCENT,
		Parent = codeRow,
	})
	code.AutoLocalize = false
	label({
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 20),
		Text = text("Club.CodeHint"),
		TextColor3 = SOFT,
		TextWrapped = true,
		Parent = clubCard,
	})
end

local function renderChest(club: any)
	clear(chestCard)
	header(chestCard, "Club.WeekHeader", 1)
	local total = label({
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 40),
		Text = text("Club.WeekMog", { mog = Format.Short(club.weekMog) }),
		TextColor3 = GOLD,
		Parent = chestCard,
	})
	Ui.outline(total, 3)
	-- Barre : jusqu'au dernier palier, avec une encoche par palier
	local last = club.chest[#club.chest]
	local bar = Ui.create("Frame", {
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundColor3 = Color3.fromRGB(16, 20, 36),
		Parent = chestCard,
	}, { Ui.corner(UDim.new(1, 0)) })
	Ui.create("Frame", {
		Size = UDim2.fromScale(math.clamp(club.weekMog / math.max(last.mog, 1), 0, 1), 1),
		BackgroundColor3 = GOLD,
		Parent = bar,
	}, { Ui.corner(UDim.new(1, 0)), Ui.gradient(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)) })
	for _, tier in club.chest do
		Ui.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(math.clamp(tier.mog / last.mog, 0, 1) * 0.98 + 0.01, 0.5),
			Size = UDim2.fromOffset(6, 26),
			BackgroundColor3 = if tier.reached then Color3.new(1, 1, 1) else GREY,
			Parent = bar,
		}, { Ui.corner(UDim.new(1, 0)) })
	end
	-- Un rang par palier : objectif, part du membre, bouton
	for index, tier in club.chest do
		local row = Ui.create("Frame", {
			LayoutOrder = 3 + index,
			Size = UDim2.new(1, 0, 0, 50),
			BackgroundColor3 = ROW,
			Parent = chestCard,
		}, { Ui.corner(UDim.new(0, 12)) })
		label({
			Position = UDim2.fromOffset(12, 4),
			Size = UDim2.new(0.55, -12, 0, 24),
			Text = text("Club.Tier", { tier = index }),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		label({
			Position = UDim2.fromOffset(12, 26),
			Size = UDim2.new(0.55, -12, 0, 20),
			Text = text("Club.TierNeed", { mog = Format.Short(tier.mog) }),
			TextColor3 = SOFT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		local claimable = tier.reached and not tier.claimed
		local action = button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.new(0.42, 0, 0, 38),
			Text = if tier.claimed
				then text("Club.Claimed")
				elseif tier.reached then text("Club.Claim", { cash = Format.Short(tier.cash) })
				else text("Club.TierLocked", { cash = Format.Short(tier.cash) }),
			BackgroundColor3 = if claimable then GREEN elseif tier.claimed then GREY else Color3.fromRGB(70, 78, 110),
			AutoButtonColor = claimable,
			Parent = row,
		})
		if claimable then
			ShopArt.shine(action, 1.6)
			action.Activated:Connect(function()
				Remotes.ClubAction:FireServer("Claim", { tier = index })
			end)
		end
	end
	if state.weekEnds then
		local ends = label({
			Name = "Ends",
			LayoutOrder = 10,
			Size = UDim2.new(1, 0, 0, 20),
			Text = timeLeft(state.weekEnds),
			TextColor3 = SOFT,
			Parent = chestCard,
		})
		ends:SetAttribute("Ends", state.weekEnds)
	end
end

local function memberRow(parent: Instance, order: number, member: any)
	local row = Ui.create("Frame", {
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = if member.id == player.UserId then Color3.fromRGB(40, 90, 90) else ROW,
		Parent = parent,
	}, { Ui.corner(UDim.new(0, 12)) })
	Ui.create("ImageLabel", {
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = Color3.fromRGB(30, 36, 60),
		Image = `rbxthumb://type=AvatarHeadShot&id={member.id}&w=150&h=150`,
		Parent = row,
	}, { Ui.corner(UDim.new(1, 0)) })
	local name = label({
		Position = UDim2.fromOffset(54, 4),
		Size = UDim2.new(0.6, -54, 0, 26),
		Text = member.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = row,
	})
	name.AutoLocalize = false
	label({
		Position = UDim2.fromOffset(54, 28),
		Size = UDim2.new(0.6, -54, 0, 16),
		Text = if member.owner then text("Club.Leader") else "",
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = row,
	})
	label({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.new(0.36, 0, 0, 22),
		Text = if member.online then text("Club.Online") else text("Club.Offline"),
		TextColor3 = if member.online then GREEN else SOFT,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
end

local function renderMembers(club: any)
	clear(membersCard)
	header(membersCard, "Club.MembersHeader", 1)
	for index, member in club.members do
		memberRow(membersCard, 1 + index, member)
	end
end

local function renderInvite(club: any)
	clear(inviteCard)
	header(inviteCard, "Club.InviteHeader", 1)
	if #club.invitable == 0 or #club.members >= club.max then
		label({
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 22),
			Text = if #club.members >= club.max then text("Club.FullHint") else text("Club.InviteNone"),
			TextColor3 = SOFT,
			TextWrapped = true,
			Parent = inviteCard,
		})
		return
	end
	for index, other in club.invitable do
		local row = Ui.create("Frame", {
			LayoutOrder = 1 + index,
			Size = UDim2.new(1, 0, 0, 48),
			BackgroundColor3 = ROW,
			Parent = inviteCard,
		}, { Ui.corner(UDim.new(0, 12)) })
		local name = label({
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(0.6, -12, 1, 0),
			Text = other.name,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		name.AutoLocalize = false
		local action = button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.new(0.36, 0, 0, 38),
			Text = text("Club.InviteButton"),
			BackgroundColor3 = ACCENT,
			Parent = row,
		})
		action.Activated:Connect(function()
			Remotes.ClubAction:FireServer("Invite", { userId = other.id })
			action.Text = text("Club.InviteSentShort")
			action.BackgroundColor3 = GREY
			action.AutoButtonColor = false
		end)
	end
end

local function renderRanking()
	clear(rankCard)
	header(rankCard, "Club.RankHeader", 1)
	local ranking = state and state.ranking or {}
	if #ranking == 0 then
		label({
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 40),
			Text = text("Club.RankEmpty"),
			TextColor3 = SOFT,
			TextWrapped = true,
			Parent = rankCard,
		})
		return
	end
	local mine = state.club and state.club.code
	local medals = { "🥇", "🥈", "🥉" }
	for index, entry in ranking do
		local row = Ui.create("Frame", {
			LayoutOrder = 1 + index,
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = if entry.code == mine then Color3.fromRGB(40, 90, 90) else ROW,
			Parent = rankCard,
		}, { Ui.corner(UDim.new(0, 12)) })
		local rank = label({
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(34, 32),
			Text = medals[index] or tostring(index),
			Parent = row,
		})
		rank.AutoLocalize = false
		local disc = emblem(row, 34, entry.icon, entry.color)
		disc.Position = UDim2.fromOffset(44, 5)
		local name = label({
			Position = UDim2.fromOffset(86, 0),
			Size = UDim2.new(0.62, -86, 1, 0),
			Text = entry.name,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		name.AutoLocalize = false
		local mog = label({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.new(0.36, 0, 0, 26),
			Text = text("Club.RankMog", { mog = Format.Short(entry.mog) }),
			TextColor3 = GOLD,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		mog.AutoLocalize = false
	end
end

local function render()
	if not panel or not state then
		return
	end
	local club = state.club
	createCard.Visible = club == nil
	joinCard.Visible = club == nil
	clubCard.Visible = club ~= nil
	chestCard.Visible = club ~= nil
	membersCard.Visible = club ~= nil
	inviteCard.Visible = club ~= nil
	leaveButton.Visible = club ~= nil
	titleLabel.Text = text("Club.Title")
	subtitleLabel.Text = if club then text("Club.SubtitleIn") else text("Club.Subtitle")
	if club then
		renderClub(club)
		renderChest(club)
		renderMembers(club)
		renderInvite(club)
		leaveArmedUntil = 0
		leaveButton.Text = text("Club.Leave")
		leaveButton.BackgroundColor3 = Color3.fromRGB(110, 50, 60)
	else
		renderCreate()
	end
	renderRanking()
end

-- ------------------------------------------------------------------ fenêtre

local function layout()
	local area = gui.AbsoluteSize
	if area.X < 1 then
		return
	end
	panel.Size = UDim2.fromOffset(math.min(MAX_WIDTH, area.X - 20), math.min(MAX_HEIGHT, area.Y - 16))
	local compact = panel.Size.Y.Offset < 480
	subtitleLabel.Visible = not compact
	local top = if compact then 58 else 100
	list.Position = UDim2.fromOffset(0, top)
	list.Size = UDim2.new(1, 0, 1, -(top + 10))
end

local function setOpen(open: boolean)
	if open == windowOpen then
		return
	end
	windowOpen = open
	panel.Visible = open
	UIController.SetStatsHidden(open, "Club")
	MinigameController.SetGameplayLocked(open, "Club")
	if open then
		unseenInvite = false
		Remotes.ClubAction:FireServer("Get")
		layout()
		render()
		list.CanvasPosition = Vector2.zero
		panelScale.Scale = 0.5
		TweenService:Create(panelScale, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	else
		nameBox:ReleaseFocus()
		codeBox:ReleaseFocus()
	end
end

local function textBox(parent: Instance, order: number, placeholderKey: string, maxLength: number): TextBox
	local box = Ui.create("TextBox", {
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = Color3.fromRGB(16, 20, 36),
		Font = Ui.Font,
		Text = "",
		PlaceholderText = "",
		PlaceholderColor3 = Color3.fromRGB(120, 130, 160),
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		ClearTextOnFocus = false,
		Parent = parent,
	}, {
		Ui.corner(UDim.new(0, 12)),
		Ui.stroke(ACCENT, 2, 0.4),
		Ui.create("UIPadding", {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
		}),
	})
	box.AutoLocalize = false
	Texts.OnReady(function()
		box.PlaceholderText = Texts.Get(placeholderKey)
	end)
	-- Longueur limitée pendant la frappe (le serveur revérifie)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local length = utf8.len(box.Text)
		if length and length > maxLength then
			box.Text = string.sub(box.Text, 1, (utf8.offset(box.Text, maxLength + 1) or #box.Text + 1) - 1)
		end
	end)
	return box
end

local function buildCreate()
	createCard = card("Create", 1)
	header(createCard, "Club.CreateHeader", 1)
	nameBox = textBox(createCard, 2, "Club.NamePlaceholder", Clubs.NameMax)
	-- Icône : grille ; couleur : pastilles ; aperçu de l'emblème à côté du bouton
	label({
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 22),
		Text = text("Club.IconLabel"),
		TextColor3 = SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = createCard,
	})
	local icons = Ui.create("Frame", {
		LayoutOrder = 4,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = createCard,
	}, {
		Ui.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(46, 46),
			CellPadding = UDim2.fromOffset(8, 8),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, icon in Clubs.Icons do
		local item = Ui.create("TextButton", {
			LayoutOrder = index,
			BackgroundColor3 = ROW,
			Font = Ui.Font,
			Text = icon,
			TextScaled = true,
			AutoButtonColor = true,
			Parent = icons,
		}, {
			Ui.corner(UDim.new(1, 0)),
			Ui.stroke(Color3.new(1, 1, 1), 3, 1),
			Ui.create("UIPadding", {
				PaddingTop = UDim.new(0, 7),
				PaddingBottom = UDim.new(0, 7),
				PaddingLeft = UDim.new(0, 7),
				PaddingRight = UDim.new(0, 7),
			}),
		})
		item.AutoLocalize = false
		Ui.juice(item)
		item.Activated:Connect(function()
			chosenIcon = index
			paintPicker()
		end)
		table.insert(iconButtons, item)
	end
	label({
		LayoutOrder = 5,
		Size = UDim2.new(1, 0, 0, 22),
		Text = text("Club.ColorLabel"),
		TextColor3 = SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = createCard,
	})
	local colors = Ui.create("Frame", {
		LayoutOrder = 6,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = createCard,
	}, {
		Ui.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(40, 40),
			CellPadding = UDim2.fromOffset(10, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, color in Clubs.Colors do
		local item = Ui.create("TextButton", {
			LayoutOrder = index,
			BackgroundColor3 = color,
			Text = "",
			AutoButtonColor = true,
			Parent = colors,
		}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.new(1, 1, 1), 2, 0.7) })
		Ui.juice(item)
		item.Activated:Connect(function()
			chosenColor = index
			paintPicker()
		end)
		table.insert(colorButtons, item)
	end
	local bottom = Ui.create("Frame", {
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundTransparency = 1,
		Parent = createCard,
	})
	preview = emblem(bottom, 60, chosenIcon, chosenColor)
	preview.Position = UDim2.fromOffset(0, 2)
	createButton = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(1, -76, 0, 56),
		BackgroundColor3 = GREEN,
		Parent = bottom,
	})
	createButton.Activated:Connect(function()
		Remotes.ClubAction:FireServer("Create", { name = nameBox.Text, icon = chosenIcon, color = chosenColor })
	end)
	createLocked = label({
		LayoutOrder = 8,
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = Color3.fromRGB(255, 150, 120),
		Visible = false,
		Parent = createCard,
	})
	paintPicker()
end

local function buildJoin()
	joinCard = card("Join", 2)
	header(joinCard, "Club.JoinHeader", 1)
	local row = Ui.create("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 50),
		BackgroundTransparency = 1,
		Parent = joinCard,
	})
	codeBox = textBox(row, 0, "Club.CodePlaceholder", Clubs.CodeLength)
	codeBox.Size = UDim2.new(0.6, -6, 1, 0)
	codeBox:GetPropertyChangedSignal("Text"):Connect(function()
		local upper = string.upper(codeBox.Text)
		if upper ~= codeBox.Text then
			codeBox.Text = upper
		end
	end)
	local join = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, -6, 1, 0),
		Text = text("Club.JoinButton"),
		BackgroundColor3 = ACCENT,
		Parent = row,
	})
	join.Activated:Connect(function()
		Remotes.ClubAction:FireServer("Join", { code = codeBox.Text })
	end)
	label({
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 20),
		Text = text("Club.JoinHint"),
		TextColor3 = SOFT,
		Parent = joinCard,
	})
end

local function buildWindow()
	gui = Ui.create("ScreenGui", { Name = "Club", ResetOnSpawn = false, DisplayOrder = 1 })
	panel = Ui.create("Frame", {
		Name = "ClubPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT),
		BackgroundColor3 = PANEL,
		Visible = false,
		Parent = gui,
	}, {
		Ui.corner(UDim.new(0, 20)),
		Ui.create("UIStroke", { Color = ACCENT, Thickness = 4 }),
		Ui.gradient(Color3.fromRGB(40, 70, 110), Color3.fromRGB(14, 16, 30)),
	})
	panelScale = Ui.create("UIScale", { Parent = panel })
	titleLabel = Ui.label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.66, 0, 0, 48),
		Text = text("Club.Title"),
		TextColor3 = ACCENT,
		Rotation = -2,
		Parent = panel,
	})
	Ui.outline(titleLabel, 4)
	subtitleLabel = Ui.label({
		Name = "Subtitle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 58),
		Size = UDim2.new(0.86, 0, 0, 30),
		Text = text("Club.Subtitle"),
		TextWrapped = true,
		Parent = panel,
	})
	Ui.outline(subtitleLabel, 2)
	local close = Ui.closeButton({ Parent = panel })
	Ui.onBack(close, function()
		setOpen(false)
	end)
	list = Ui.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = ACCENT,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = panel,
	}, {
		Ui.create("UIListLayout", {
			Padding = UDim.new(0, 12),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Ui.create("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 16) }),
	})
	buildCreate()
	buildJoin()
	clubCard = card("ClubInfo", 3)
	chestCard = card("Chest", 4)
	membersCard = card("Members", 5)
	inviteCard = card("Invite", 6)
	rankCard = card("Ranking", 7)
	tipLabel = label({
		LayoutOrder = 8,
		Size = UDim2.new(1, -24, 0, 40),
		Text = text("Club.Bonus"),
		TextColor3 = SOFT,
		TextWrapped = true,
		Parent = list,
	})
	tipLabel.TextStrokeTransparency = 1
	leaveButton = button({
		LayoutOrder = 9,
		Size = UDim2.new(0.6, 0, 0, 48),
		BackgroundColor3 = Color3.fromRGB(110, 50, 60),
		Text = text("Club.Leave"),
		Visible = false,
		Parent = list,
	})
	-- Quitter : deux appuis (le premier arme le bouton pendant 3 secondes)
	leaveButton.Activated:Connect(function()
		if os.clock() < leaveArmedUntil then
			leaveArmedUntil = 0
			Remotes.ClubAction:FireServer("Leave")
			return
		end
		leaveArmedUntil = os.clock() + 3
		leaveButton.Text = text("Club.LeaveConfirm")
		leaveButton.BackgroundColor3 = RED
		task.delay(3, function()
			if leaveArmedUntil > 0 and os.clock() >= leaveArmedUntil then
				leaveButton.Text = text("Club.Leave")
				leaveButton.BackgroundColor3 = Color3.fromRGB(110, 50, 60)
			end
		end)
	end)
	Ui.markModal(panel, close)
	gui.Parent = player:WaitForChild("PlayerGui")
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if windowOpen then
			layout()
		end
	end)
end

-- ------------------------------------------------------------------ invitation reçue

local inviteGui: ScreenGui? = nil

local function showInvite(info: any)
	if typeof(info) ~= "table" then
		return
	end
	if inviteGui then
		inviteGui:Destroy()
	end
	unseenInvite = true
	local screen = Ui.create("ScreenGui", { Name = "ClubInvite", ResetOnSpawn = false, DisplayOrder = 6 })
	inviteGui = screen
	local box = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -200),
		Size = UDim2.new(0.92, 0, 0, 150),
		BackgroundColor3 = PANEL,
		Parent = screen,
	}, {
		Ui.corner(UDim.new(0, 18)),
		Ui.create("UIStroke", { Color = ACCENT, Thickness = 3 }),
		Ui.create("UISizeConstraint", { MaxSize = Vector2.new(440, 150) }),
	})
	local disc = emblem(box, 64, info.icon, info.color)
	disc.Position = UDim2.fromOffset(14, 14)
	local title = label({
		Position = UDim2.fromOffset(90, 12),
		Size = UDim2.new(1, -104, 0, 30),
		Text = text("Club.InviteTitle", { from = info.from }),
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = box,
	})
	title.AutoLocalize = false
	local body = label({
		Position = UDim2.fromOffset(90, 44),
		Size = UDim2.new(1, -104, 0, 36),
		Text = text("Club.InviteBody", { name = info.name, members = info.members, max = info.max }),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = box,
	})
	body.AutoLocalize = false
	local function close(accepted: boolean)
		if inviteGui ~= screen then
			return
		end
		inviteGui = nil
		Remotes.ClubAction:FireServer("Answer", { accepted = accepted })
		screen:Destroy()
	end
	local yes = button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -12),
		Size = UDim2.new(0.5, -20, 0, 44),
		Text = text("Club.Accept"),
		BackgroundColor3 = GREEN,
		Parent = box,
	})
	local no = button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -12),
		Size = UDim2.new(0.5, -20, 0, 44),
		Text = text("Club.Decline"),
		BackgroundColor3 = GREY,
		Parent = box,
	})
	yes.Activated:Connect(function()
		close(true)
	end)
	no.Activated:Connect(function()
		close(false)
	end)
	screen.Parent = player:WaitForChild("PlayerGui")
	TweenService:Create(box, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 70),
	}):Play()
	task.delay(typeof(info.time) == "number" and info.time or Clubs.InviteTime, function()
		if inviteGui == screen then
			inviteGui = nil
			screen:Destroy()
		end
	end)
end

-- ------------------------------------------------------------------ nom du club sous le surnom

local tags: { [Player]: BillboardGui } = {}

local function updateTag(who: Player)
	local name = who:GetAttribute("ClubName")
	local character = who.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local tag = tags[who]
	if typeof(name) ~= "string" or not head then
		if tag then
			tag:Destroy()
			tags[who] = nil
		end
		return
	end
	if not tag or tag.Adornee ~= head then
		if tag then
			tag:Destroy()
		end
		tag = Ui.create("BillboardGui", {
			Name = "ClubTag",
			Adornee = head,
			Size = UDim2.fromOffset(170, 24),
			StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + 1.1, 0),
			MaxDistance = Clubs.TagDistance,
			LightInfluence = 0,
			Parent = head,
		})
		local pill = Ui.create("Frame", {
			Name = "Pill",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(16, 20, 36),
			BackgroundTransparency = 0.25,
			Parent = tag,
		}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.new(1, 1, 1), 1.5, 0.2) })
		local line = Ui.label({
			Name = "Line",
			Position = UDim2.fromOffset(6, 2),
			Size = UDim2.new(1, -12, 1, -4),
			Parent = pill,
		})
		line.AutoLocalize = false
		tags[who] = tag :: BillboardGui
	end
	-- La tête est relevée aux stades très musclés : le badge reste au-dessus
	local lift = Look.HeadOffset(character :: Model)
	local above = Vector3.new(0, head.Size.Y / 2 + 1.1, 0) + lift;
	(tag :: BillboardGui).StudsOffsetWorldSpace = above
	local pill = (tag :: BillboardGui):FindFirstChild("Pill") :: Frame
	local line = pill:FindFirstChild("Line") :: TextLabel
	local icon = Clubs.Icons[who:GetAttribute("ClubIcon") :: number] or Clubs.Icons[1]
	local color = Clubs.Colors[who:GetAttribute("ClubColor") :: number] or Clubs.Colors[1]
	line.Text = text("Club.Tag", { icon = icon, name = name })
	line.TextColor3 = Ui.shade(color, 1.35)
	local stroke = pill:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color
	end
end

local function watchPlayer(who: Player)
	for _, attribute in { "ClubName", "ClubIcon", "ClubColor" } do
		who:GetAttributeChangedSignal(attribute):Connect(function()
			updateTag(who)
		end)
	end
	who.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		character:GetAttributeChangedSignal("HeadLift"):Connect(function()
			updateTag(who)
		end)
		updateTag(who)
	end)
	if who.Character then
		who.Character:GetAttributeChangedSignal("HeadLift"):Connect(function()
			updateTag(who)
		end)
	end
	updateTag(who)
end

-- ------------------------------------------------------------------ démarrage

function ClubController.Open()
	setOpen(true)
end

-- Pastille de la case du menu : une part du coffre à réclamer, ou une invitation pas vue
function ClubController.HasClaim(): boolean
	if unseenInvite then
		return true
	end
	local club = state and state.club
	if club then
		for _, tier in club.chest do
			if tier.reached and not tier.claimed then
				return true
			end
		end
	end
	return false
end

function ClubController.Init(controllers)
	UIController = controllers.UIController
	MinigameController = controllers.MinigameController
end

function ClubController.Start()
	buildWindow()
	Remotes.ClubState.OnClientEvent:Connect(function(newState)
		if typeof(newState) ~= "table" then
			return
		end
		local hadClub = state and state.club ~= nil
		state = newState
		-- Création ou adhésion réussie : les champs se vident, la fenêtre remonte en haut
		if newState.club and not hadClub then
			nameBox.Text = ""
			codeBox.Text = ""
			list.CanvasPosition = Vector2.zero
		end
		if windowOpen then
			render()
		end
	end)
	Remotes.ClubInvite.OnClientEvent:Connect(showInvite)
	Remotes.ClubReward.OnClientEvent:Connect(function(info)
		if typeof(info) ~= "table" or typeof(info.cash) ~= "number" then
			return
		end
		ShopArt.Celebrate({
			color = GOLD,
			icon = Texts.Get("Club.ChestIcon"),
			title = Texts.Get("Club.Reward", { cash = Format.Short(info.cash) }),
			subtitle = Texts.Get("Club.Tier", { tier = info.tier }),
			glyphs = { "💰", "💪", "✨" },
			duration = 2.4,
		})
	end)
	-- Compte à rebours de la semaine, une fois par seconde
	task.spawn(function()
		while true do
			task.wait(1)
			if windowOpen and state and state.weekEnds then
				local ends = chestCard:FindFirstChild("Ends")
				if ends and ends:IsA("TextLabel") then
					ends.Text = timeLeft(state.weekEnds)
				end
			end
		end
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, who in Players:GetPlayers() do
		task.spawn(watchPlayer, who)
	end
	Players.PlayerRemoving:Connect(function(who)
		local tag = tags[who]
		if tag then
			tag:Destroy()
			tags[who] = nil
		end
	end)
	-- Studio seulement : LocalPlayer.ClubDev ouvre la fenêtre (`:Fire("Open")`) ou simule une invitation
	if RunService:IsStudio() then
		local dev = Instance.new("BindableEvent")
		dev.Name = "ClubDev"
		dev.Event:Connect(function(action: string, info: any)
			if action == "Open" then
				setOpen(true)
			elseif action == "Close" then
				setOpen(false)
			elseif action == "Invite" then
				showInvite(info)
			end
		end)
		dev.Parent = player
	end
end

return ClubController
