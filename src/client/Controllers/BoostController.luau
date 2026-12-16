-- Boosts temporaires (D47) côté client : la boutique du camion à shakes / du distributeur, et un badge sous le HUD
-- avec le boost en cours et son minuteur. Le serveur décide de tout (BoostService) ; ici, on affiche.
-- Garde-manger (D114) : les achats vont dans le sac du joueur. Le badge (« Snacks » sans boost, minuteur pendant un
-- boost) ouvre le sac, où l'on mange un aliment, un seul boost à la fois (touche F, croix bas de la manette).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Boosts = require(ReplicatedStorage.Shared.Config.Boosts)
local Rewards = require(ReplicatedStorage.Shared.Config.Rewards)
local Stages = require(ReplicatedStorage.Shared.Config.Stages)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Preview3D = require(script.Parent.Parent.Preview3D)
local Ui = require(script.Parent.Parent.Ui)

local SHOP_TAG = "BoostShop"

local player = Players.LocalPlayer

local MinigameController
local UIController
local SnackController
local StoreController

local panel: Frame
local list: ScrollingFrame
local bag: Frame
local bagList: ScrollingFrame
local bagHint: TextLabel
local cash = 0
local stage = 1
local active: { id: string?, endsAt: number } = { id = nil, endsAt = 0 }
local stock: { [string]: number } = {}
-- Bien reposé (D111, meubles de la maison), boost de Mog acheté en Robux (D128), bonus d'équipe et Golden Pump Hour
-- (D131) : affichés par les badges d'état (plus bas)
local rest = { bonus = 0, endsAt = 0, home = false }
local paid = { multiplier = 1, endsAt = 0, total = 1 } -- endsAt sur l'horloge locale (os.clock)

local BoostController = {}

local function sortedBoosts(): { string }
	local ids = {}
	for id in Boosts do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return Boosts[a].order < Boosts[b].order
	end)
	return ids
end

local function stockTotal(): number
	local total = 0
	for _, count in stock do
		total += count
	end
	return total
end

local function boostRunning(): boolean
	return active.id ~= nil and Boosts[active.id] ~= nil and active.endsAt > workspace:GetServerTimeNow()
end

local function clearRows(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

-- Aperçu 3D de l'aliment qui tourne (D121), bordé de sa couleur, avec un texte optionnel (nombre en réserve)
local function swatch(boostId: string, text: string?, parent: Instance)
	local view = Preview3D.new(parent, {
		Name = "Preview",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(52, 52),
	})
	local stroke = view.frame:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = Boosts[boostId].color
		stroke.Transparency = 0.1
	end
	Preview3D.Show(view, SnackController.BuildFood(boostId))
	if text then
		Ui.label({
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 2, 1, 2),
			Size = UDim2.fromOffset(30, 20),
			BackgroundTransparency = 0.15,
			BackgroundColor3 = Color3.fromRGB(20, 18, 30),
			Text = text,
			ZIndex = 3,
			Parent = view.frame,
		})
	end
end

local function effectText(boost): string
	return Texts.Get("Boost.Effect", { multiplier = boost.mogMultiplier, minutes = math.ceil(boost.duration / 60) })
end

-- ------------------------------------------------------------------ boutique

local function render()
	clearRows(list)
	for index, id in sortedBoosts() do
		local boost = Boosts[id]
		local owned = stock[id] or 0
		local row = Ui.create("Frame", {
			Name = id,
			Size = UDim2.new(1, -12, 0, 64),
			BackgroundColor3 = Color3.fromRGB(40, 35, 55),
			BackgroundTransparency = 0.2,
			LayoutOrder = index,
			Parent = list,
		}, { Ui.corner(UDim.new(0, 10)) })
		swatch(id, if owned > 0 then Texts.Get("Boost.Count", { count = owned }) else nil, row)
		Ui.label({
			Position = UDim2.fromOffset(66, 6),
			Size = UDim2.new(1, -216, 0, 28),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = Texts.Get(`Boost.{id}`),
			Parent = row,
		})
		Ui.label({
			Position = UDim2.fromOffset(66, 36),
			Size = UDim2.new(1, -216, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Color3.fromRGB(200, 200, 210),
			Text = effectText(boost),
			Parent = row,
		})
		local locked = stage < boost.requiredStage
		local full = owned >= Balance.BoostShop.MaxStock
		local text = if locked
			then Texts.Get("Boost.Locked", { stage = Texts.Get(`Stage.{Stages.List[boost.requiredStage].id}`) })
			elseif full then Texts.Get("Boost.BagFull")
			else Texts.Get("Boost.Buy", { price = Format.Short(boost.price) })
		local button = Ui.button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(136, 46),
			BackgroundColor3 = if locked or full
				then Color3.fromRGB(60, 60, 60)
				elseif cash >= boost.price then Color3.fromRGB(60, 150, 70)
				else Color3.fromRGB(110, 50, 50),
			Text = text,
			Parent = row,
		})
		button.Activated:Connect(function()
			if not locked and not full then
				Remotes.BuyBoost:FireServer(id)
			end
		end)
	end
end

local function open()
	BoostController.CloseBag()
	panel.Visible = true
	UIController.SetStatsHidden(true, "Boost")
	MinigameController.SetGameplayLocked(true, "Boost")
	render()
end

local function close()
	panel.Visible = false
	UIController.SetStatsHidden(false, "Boost")
	MinigameController.SetGameplayLocked(false, "Boost")
end

-- ------------------------------------------------------------------ sac à repas

local function renderBag()
	clearRows(bagList)
	local running = boostRunning()
	bagHint.Text = if stockTotal() == 0
		then Texts.Get("Boost.BagEmpty")
		elseif running then Texts.Get("Boost.OneAtATime", { boost = Texts.Get(`Boost.{active.id}`) })
		else Texts.Get("Boost.BagHint")
	local first: GuiButton? = nil
	for index, id in sortedBoosts() do
		local count = stock[id] or 0
		if count < 1 then
			continue
		end
		local boost = Boosts[id]
		local row = Ui.create("Frame", {
			Name = id,
			Size = UDim2.new(1, -12, 0, 62),
			BackgroundColor3 = Color3.fromRGB(40, 35, 55),
			BackgroundTransparency = 0.2,
			LayoutOrder = index,
			Parent = bagList,
		}, { Ui.corner(UDim.new(0, 10)) })
		swatch(id, Texts.Get("Boost.Count", { count = count }), row)
		Ui.label({
			Position = UDim2.fromOffset(66, 6),
			Size = UDim2.new(1, -182, 0, 28),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = Texts.Get(`Boost.{id}`),
			Parent = row,
		})
		Ui.label({
			Position = UDim2.fromOffset(66, 36),
			Size = UDim2.new(1, -182, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Color3.fromRGB(200, 200, 210),
			Text = effectText(boost),
			Parent = row,
		})
		local eat = Ui.button({
			Name = "Eat",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(104, 46),
			BackgroundColor3 = if running then Color3.fromRGB(60, 60, 60) else Color3.fromRGB(60, 150, 70),
			AutoButtonColor = not running,
			Text = Texts.Get("Boost.Eat"),
			Parent = row,
		})
		first = first or eat
		eat.Activated:Connect(function()
			if not boostRunning() then
				Remotes.EatBoost:FireServer(id)
				BoostController.CloseBag()
			end
		end)
	end
	Ui.markModal(bag, first)
end

function BoostController.OpenBag()
	if bag.Visible or panel.Visible or MinigameController.IsGameplayLocked() then
		return
	end
	bag.Visible = true
	UIController.SetStatsHidden(true, "Snacks")
	MinigameController.SetGameplayLocked(true, "Snacks")
	renderBag()
end

function BoostController.CloseBag()
	if bag and bag.Visible then
		bag.Visible = false
		UIController.SetStatsHidden(false, "Snacks")
		MinigameController.SetGameplayLocked(false, "Snacks")
	end
end

function BoostController.IsBagOpen(): boolean
	return bag ~= nil and bag.Visible
end

-- ------------------------------------------------------------------ badges

local function clock(seconds: number): string
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, math.floor(seconds % 60))
	end
	return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

-- Badges d'état (boost, repos, boost Robux, amis, Golden Pump Hour). Deux formes :
-- - ordinateur : des bandeaux empilés sous le HUD, avec le texte complet ;
-- - écran tactile (refonte du 29/11/2026, comme les gros jeux Roblox) : une rangée de PASTILLES carrées sous les
--   compteurs, icône + petite étiquette (x1.5, +10 %) + minuteur, et une jauge fine. Le toucher d'une pastille montre
--   le texte complet dans une bulle (ou ouvre le sac / la boutique, comme avant). Cinq bandeaux de 250 × 32 prenaient
--   près de la moitié de la hauteur d'un iPhone en paysage ; la rangée tient sur une ligne de 46 pixels.
type Chip = {
	frame: TextButton,
	label: TextLabel,
	bar: Frame,
	icon: TextLabel,
	tag: TextLabel,
	time: TextLabel,
	text: string,
}
type ChipState = { text: string, icon: string, tag: string, time: string, ratio: number }
local CHIP = Balance.StatusChips
local CHIP_ORDER = { "Boost", "Rest", "Paid", "Friend", "Golden" }
local chips: { [string]: Chip } = {}
local compact = false
local barSize = UDim2.fromOffset(300, 32)
local barPosition = UDim2.new(0.5, 0, 0, 118)
local tooltip: TextLabel
local tooltipUntil = 0

local function showTooltip(chip: Chip)
	tooltip.Text = chip.text
	tooltip.Visible = true
	tooltip.Position = chip.frame.Position + UDim2.fromOffset(0, chip.frame.Size.Y.Offset + 8)
	tooltipUntil = os.clock() + CHIP.TooltipSeconds
end

local function placeChips(states: { [string]: ChipState? })
	local visible: { Chip } = {}
	for _, id in CHIP_ORDER do
		local chip = chips[id]
		local state = states[id]
		chip.frame.Visible = state ~= nil
		if state then
			chip.text = state.text
			chip.label.Text = state.text
			chip.icon.Text = state.icon
			chip.tag.Text = state.tag
			chip.tag.Visible = compact and state.tag ~= ""
			chip.time.Text = state.time
			chip.bar.Size = UDim2.fromScale(math.clamp(state.ratio, 0, 1), 1)
			table.insert(visible, chip)
		end
	end
	if compact then
		-- Rangée centrée sous les compteurs
		local width = #visible * CHIP.Size + math.max(#visible - 1, 0) * CHIP.Gap
		for index, chip in visible do
			local x = -width / 2 + (index - 1) * (CHIP.Size + CHIP.Gap) + CHIP.Size / 2
			chip.frame.Size = UDim2.fromOffset(CHIP.Size, CHIP.Size)
			chip.frame.Position = barPosition + UDim2.fromOffset(x, 0)
		end
	else
		for index, chip in visible do
			chip.frame.Size = barSize
			chip.frame.Position = barPosition + UDim2.fromOffset(0, (index - 1) * (barSize.Y.Offset + 4))
		end
	end
	for _, chip in chips do
		chip.label.Visible = not compact
		chip.icon.Visible = compact
		chip.time.Visible = compact
	end
	if os.clock() > tooltipUntil then
		tooltip.Visible = false
	end
end

local function updateBadge()
	local states: { [string]: ChipState? } = {}
	local now = workspace:GetServerTimeNow()
	local remaining = active.endsAt - now
	local boost = active.id and Boosts[active.id]
	local running = boost ~= nil and remaining > 0
	local total = stockTotal()
	-- Le sac seul (sans boost) se cache pendant les activités et les fenêtres
	local locked = MinigameController.IsGameplayLocked() and not bag.Visible
	chips.Boost.frame.Active = not locked
	if running and boost then
		states.Boost = {
			text = Texts.Get(if total > 0 then "Boost.ActiveBag" else "Boost.ActiveTimer", {
				boost = Texts.Get(`Boost.{active.id}`),
				multiplier = boost.mogMultiplier,
				time = clock(remaining),
				count = total,
			}),
			icon = Texts.Get("Boost.ChipActive"),
			tag = Texts.Get("Boost.ChipMultiplier", { multiplier = boost.mogMultiplier }),
			time = clock(remaining),
			ratio = remaining / boost.duration,
		}
		chips.Boost.bar.BackgroundColor3 = boost.color
	elseif total > 0 and not locked then
		states.Boost = {
			text = Texts.Get("Boost.Snacks", { count = total }),
			icon = Texts.Get("Boost.ChipSnacks"),
			tag = Texts.Get("Boost.ChipCount", { count = total }),
			time = "",
			ratio = 0,
		}
	end

	local restLeft = rest.endsAt - now
	if rest.bonus > 0 and (rest.home or restLeft > 0) then
		local percent = Format.Gain(rest.bonus * 100)
		states.Rest = {
			text = if rest.home
				then Texts.Get("Rest.BadgeHome", { percent = percent })
				else Texts.Get("Rest.Badge", { percent = percent, time = clock(restLeft) }),
			icon = Texts.Get(if rest.home then "Rest.ChipHome" else "Rest.ChipIcon"),
			tag = Texts.Get("Boost.ChipPercent", { percent = percent }),
			time = if rest.home then "" else clock(restLeft),
			ratio = if rest.home then 1 else restLeft / Balance.Rest.Duration,
		}
	end

	local paidLeft = paid.endsAt - os.clock()
	if paidLeft > 0 then
		states.Paid = {
			text = Texts.Get("Store.BoostBadge", { multiplier = paid.multiplier, time = clock(paidLeft) }),
			icon = Texts.Get("Store.BoostChipIcon"),
			tag = Texts.Get("Boost.ChipMultiplier", { multiplier = paid.multiplier }),
			time = clock(paidLeft),
			ratio = paidLeft / paid.total,
		}
	end

	local friendBonus = tonumber(player:GetAttribute("FriendBonus")) or 0
	if friendBonus > 0 then
		states.Friend = {
			text = Texts.Get("Rewards.FriendBadge", { percent = friendBonus }),
			icon = Texts.Get("Rewards.FriendChipIcon"),
			tag = Texts.Get("Boost.ChipPercent", { percent = friendBonus }),
			time = "",
			ratio = 1,
		}
	end

	local starts = tonumber(workspace:GetAttribute("GoldenHourStart")) or math.huge
	local ends = tonumber(workspace:GetAttribute("GoldenHourEnd")) or math.huge
	local golden = Rewards.GoldenHour
	local goldenRunning = now >= starts and now < ends
	if goldenRunning or (starts > now and starts - now <= golden.AnnounceBefore) then
		states.Golden = {
			text = if goldenRunning
				then Texts.Get("Rewards.GoldenActive", { multiplier = golden.Multiplier, time = clock(ends - now) })
				else Texts.Get("Rewards.GoldenSoon", { time = clock(starts - now) }),
			icon = Texts.Get("Rewards.GoldenChipIcon"),
			tag = if goldenRunning then Texts.Get("Boost.ChipMultiplier", { multiplier = golden.Multiplier }) else "",
			time = clock(if goldenRunning then ends - now else starts - now),
			ratio = if goldenRunning then (ends - now) / golden.Duration else 0,
		}
	end

	-- D131 : une fenêtre d'un autre écran est ouverte (semaine, nouveautés, boutique…) : les badges ne la couvrent pas
	if UIController.IsWindowOpen() and not panel.Visible and not bag.Visible then
		table.clear(states)
		tooltipUntil = 0
	end
	placeChips(states)
end

-- Un badge : bandeau (texte complet, jauge en bas) ou pastille (icône, étiquette, minuteur, jauge)
local function makeChip(id: string, fill: Color3, accent: Color3, textColor: Color3?): Chip
	local frame = Ui.create("TextButton", {
		Name = `Status{id}`,
		Text = "",
		AutoButtonColor = true,
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = fill,
		BackgroundTransparency = 0.12,
		Visible = false,
	}, { Ui.corner(UDim.new(0, 10)), Ui.stroke(accent, 1.5, 0.2) })
	local track = Ui.create("Frame", {
		Name = "Track",
		Position = UDim2.new(0, 5, 1, -6),
		Size = UDim2.new(1, -10, 0, 3),
		BackgroundColor3 = Color3.fromRGB(60, 60, 70),
		BorderSizePixel = 0,
		Parent = frame,
	})
	local bar = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Parent = track,
	})
	local label = Ui.label({
		Position = UDim2.fromOffset(8, 2),
		Size = UDim2.new(1, -16, 1, -8),
		TextColor3 = textColor or Color3.new(1, 1, 1),
		Parent = frame,
	})
	local icon = Ui.label({
		Position = UDim2.fromScale(0.16, 0.05),
		Size = UDim2.fromScale(0.68, 0.55),
		Parent = frame,
	})
	local time = Ui.label({
		Position = UDim2.new(0, 2, 0.58, 0),
		Size = UDim2.new(1, -4, 0.3, 0),
		TextColor3 = textColor or Color3.new(1, 1, 1),
		Parent = frame,
	})
	Ui.outline(time, 1.5)
	local tag = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 8, 0, -7),
		Size = UDim2.fromOffset(CHIP.TagWidth, CHIP.TagHeight),
		BackgroundTransparency = 0,
		BackgroundColor3 = accent,
		TextColor3 = Color3.fromRGB(30, 20, 10),
		TextStrokeTransparency = 1,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.corner(UDim.new(1, 0)).Parent = tag
	local chip: Chip = { frame = frame, label = label, bar = bar, icon = icon, tag = tag, time = time, text = "" }
	chips[id] = chip
	return chip
end

local function buildGui()
	local gui = Ui.create("ScreenGui", { Name = "Boosts", ResetOnSpawn = false, DisplayOrder = 4 })

	-- Boost en cours (ou sac) : ouvre le sac
	local boostChip = makeChip("Boost", Color3.fromRGB(25, 20, 40), Color3.fromRGB(255, 200, 60))
	boostChip.frame.Activated:Connect(function()
		if bag.Visible then
			BoostController.CloseBag()
		else
			BoostController.OpenBag()
		end
	end)
	makeChip("Rest", Color3.fromRGB(25, 20, 40), Color3.fromRGB(120, 200, 255))
	-- Boost Robux : ouvre l'onglet Boosts de la boutique
	local paidChip =
		makeChip("Paid", Color3.fromRGB(70, 48, 12), Color3.fromRGB(255, 210, 60), Color3.fromRGB(255, 225, 120))
	paidChip.frame.Activated:Connect(function()
		if StoreController and not MinigameController.IsGameplayLocked() then
			StoreController.Open("Boosts")
		end
	end)
	makeChip("Friend", Color3.fromRGB(16, 60, 40), Color3.fromRGB(90, 230, 140), Color3.fromRGB(170, 255, 200))
	makeChip("Golden", Color3.fromRGB(90, 60, 0), Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 235, 140))
	-- Bien reposé, amis, Golden Pump Hour : le toucher montre le texte complet (pastilles seulement)
	for _, id in { "Rest", "Friend", "Golden" } do
		local chip = chips[id]
		chip.frame.Activated:Connect(function()
			if compact then
				showTooltip(chip)
			end
		end)
	end
	for _, id in CHIP_ORDER do
		chips[id].frame.Parent = gui
	end
	tooltip = Ui.label({
		Name = "StatusTooltip",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(CHIP.TooltipWidth, CHIP.TooltipHeight),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Color3.fromRGB(20, 18, 30),
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	Ui.corner(UDim.new(0, 8)).Parent = tooltip
	Ui.create("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
		Parent = tooltip,
	})

	panel = Ui.panel({
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromScale(0.9, 0.8),
		Visible = false,
		Parent = gui,
	})
	Ui.create("UISizeConstraint", { MaxSize = Vector2.new(560, 440), Parent = panel })
	Ui.label({
		Position = UDim2.fromOffset(60, 12),
		Size = UDim2.new(1, -120, 0, 38),
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Text = Texts.Get("Boost.Title"),
		Parent = panel,
	})
	Ui.label({
		Position = UDim2.fromOffset(16, 52),
		Size = UDim2.new(1, -32, 0, 20),
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(200, 200, 210),
		Text = Texts.Get("Boost.Subtitle"),
		Parent = panel,
	})
	list = Ui.create("ScrollingFrame", {
		Position = UDim2.fromOffset(16, 82),
		Size = UDim2.new(1, -32, 1, -96),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = panel,
	}, { Ui.create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local closeButton = Ui.closeButton({ Text = Texts.Get("Shop.Close"), Parent = panel })
	Ui.markModal(panel)
	Ui.onBack(closeButton, close)

	-- Sac à repas
	bag = Ui.panel({
		Name = "Bag",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromScale(0.9, 0.7),
		Visible = false,
		Parent = gui,
	})
	Ui.create("UISizeConstraint", { MaxSize = Vector2.new(480, 380), Parent = bag })
	Ui.label({
		Position = UDim2.fromOffset(60, 12),
		Size = UDim2.new(1, -120, 0, 36),
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Text = Texts.Get("Boost.BagTitle"),
		Parent = bag,
	})
	bagHint = Ui.label({
		Position = UDim2.fromOffset(16, 50),
		Size = UDim2.new(1, -32, 0, 22),
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(200, 200, 210),
		Parent = bag,
	})
	bagList = Ui.create("ScrollingFrame", {
		Position = UDim2.fromOffset(16, 80),
		Size = UDim2.new(1, -32, 1, -94),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = bag,
	}, { Ui.create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local bagClose = Ui.closeButton({ Text = Texts.Get("Shop.Close"), Parent = bag })
	Ui.markModal(bag)
	Ui.onBack(bagClose, BoostController.CloseBag)
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Écran tactile : rangée de pastilles juste sous les compteurs (paysage : dans la rangée du haut, D82 ; portrait :
	-- sous la pastille d'objectif). Ordinateur : bandeaux empilés sous le HUD.
	Ui.watchViewport(function()
		local touch = UserInputService.TouchEnabled
		local touchLandscape = touch and not Ui.isPhonePortrait()
		gui.IgnoreGuiInset = touchLandscape
		compact = touch
		barPosition = if touchLandscape
			then UDim2.new(0.5, 0, 0, CHIP.LandscapeTop)
			elseif touch then UDim2.new(0.5, 0, 0, CHIP.PortraitTop)
			else UDim2.new(0.5, 0, 0, 118)
		updateBadge()
	end)
end

function BoostController.Init(controllers)
	MinigameController = controllers.MinigameController
	UIController = controllers.UIController
	SnackController = controllers.SnackController
	StoreController = controllers.StoreController
end

function BoostController.Start()
	buildGui()
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local parent = prompt.Parent
		if parent and CollectionService:HasTag(parent, SHOP_TAG) then
			open()
		end
	end)
	Remotes.StatsChanged.OnClientEvent:Connect(function(stats)
		cash = stats.Cash
		stage = stats.Stage or stage
		if panel.Visible then
			render()
		end
	end)
	Remotes.RestState.OnClientEvent:Connect(function(state)
		rest = { bonus = state.bonus or 0, endsAt = state.endsAt or 0, home = state.home == true }
		updateBadge()
	end)
	Remotes.BoostState.OnClientEvent:Connect(function(state)
		if typeof(state) ~= "table" then
			return
		end
		active = { id = state.id, endsAt = state.endsAt or 0 }
		local info = state.paid
		if typeof(info) == "table" and typeof(info.remaining) == "number" then
			local left = math.max(info.remaining, 0)
			-- La jauge se vide par rapport au plus long temps vu depuis que le boost tourne
			local total = if paid.endsAt > os.clock() then math.max(paid.total, left) else left
			paid =
				{ multiplier = tonumber(info.multiplier) or 1, endsAt = os.clock() + left, total = math.max(total, 1) }
		end
		stock = if typeof(state.stock) == "table" then state.stock else {}
		updateBadge()
		if panel.Visible then
			render()
		end
		if bag.Visible then
			renderBag()
		end
	end)
	-- Touche F (clavier) et croix bas (manette) : ouvrir ou fermer le sac
	UserInputService.InputBegan:Connect(function(input, processed)
		-- En combat, F sert au combat (fléchir, saisir) : le sac reste fermé (FightHudController)
		if processed or player:GetAttribute("InFight") then
			return
		end
		-- (sac ouvert, la croix sert à choisir un bouton : seul B le ferme à la manette)
		if input.KeyCode == Enum.KeyCode.F and bag.Visible then
			BoostController.CloseBag()
		elseif (input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.DPadDown) and stockTotal() > 0 then
			BoostController.OpenBag()
		end
	end)
	task.spawn(function()
		local wasRunning = false
		while true do
			updateBadge()
			-- Le boost vient de finir, sac ouvert : les boutons « Manger » se réactivent
			local running = boostRunning()
			if running ~= wasRunning then
				wasRunning = running
				if bag.Visible then
					renderBag()
				end
			end
			task.wait(0.5)
		end
	end)
end

return BoostController
