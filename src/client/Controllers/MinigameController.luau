-- Runs de mini-jeu côté client (série d'exercice, aide, manche de boss) : ouvre le bon mini-jeu,
-- envoie les répétitions au serveur, affiche le feedback et l'écran de fin de série.
-- Le client ne calcule aucun gain : il affiche ce que le serveur confirme.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CameraFraming = require(script.Parent.Parent.CameraFraming)
local MinigameKit = require(script.Parent.Parent.MinigameKit)
local Ui = require(script.Parent.Parent.Ui)

local Minigames = script.Parent.Parent.Minigames

local QUALITY_COLORS = {
	Perfect = Color3.fromRGB(255, 215, 40),
	Good = Color3.fromRGB(90, 230, 90),
	Miss = Color3.fromRGB(170, 170, 170),
}

-- Couleur du combo selon son multiplicateur (x1.2, x1.5, x2)
local COMBO_COLORS = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(120, 220, 255),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(255, 90, 40),
}

local player = Players.LocalPlayer

local UIController
local MasteryController
-- Vitesse et saut d'origine, mémorisés pendant qu'un run bloque le personnage
-- Valeurs de déplacement d'avant le blocage, pour CE personnage-là (un nouveau personnage a les siennes)
local savedMovement: { humanoid: Humanoid, walkSpeed: number, jumpHeight: number, jumpPower: number }? = nil

local gui: ScreenGui
local endPanel: Frame
local endLabel: TextLabel
local gradeLabel: TextLabel
local starsLabel: TextLabel
local accuracyLabel: TextLabel
local recordLabel: TextLabel
local continueButton: TextButton
local doneButton: TextButton

-- Couleur de chaque note
local GRADE_COLORS = {
	S = Color3.fromRGB(255, 210, 60),
	A = Color3.fromRGB(90, 220, 90),
	B = Color3.fromRGB(110, 180, 255),
	C = Color3.fromRGB(200, 200, 200),
}
local GRADE_STARS = { S = 3, A = 2, B = 1, C = 0 }
-- Hauteur de l'écran de fin de série (D139 : + la barre de maîtrise)
local END_HEIGHT = 300
local lastExerciseId: string? = nil
local pendingContinue = false

type Current = {
	kind: string,
	id: string,
	total: number,
	interval: number,
	tempoRamp: number?,
	minigame: any,
	root: Frame,
	counter: TextLabel,
	feedback: TextLabel,
	gainLabel: TextLabel,
	comboLabel: TextLabel,
	comboSize: Vector2, -- taille normale du combo (plus étroite dans la colonne d'un téléphone en paysage)
	fire: Frame,
	streak: number,
	lastLocalRep: number,
	startedAt: number,
	sent: number, -- répétitions envoyées au serveur
	gained: number, -- somme des gains confirmés par le serveur
	connections: { RBXScriptConnection },
}

local current: Current? = nil
local SettingsController
local SprintController

local MinigameController = {}
MinigameController.LastCombo = 1

-- Bloque le personnage sur place (le client contrôle son propre personnage).
-- On n'utilise pas PlayerModule : les versions récentes de Roblox ne le fournissent plus.
-- Pendant un mini-jeu ou une fenêtre, les étiquettes flottantes du décor (noms des PNJ, icônes des lieux, repères)
-- sont masquées : elles passaient devant les textes du mini-jeu
local hiddenTags: { BillboardGui } = {}
local TAG_NAMES = { NameTag = true, LandmarkIcon = true, HomeIcon = true, EventMarker = true }
local function setWorldTagsHidden(hidden: boolean)
	if hidden then
		if #hiddenTags > 0 then
			return
		end
		for _, tag in workspace:GetDescendants() do
			if tag:IsA("BillboardGui") and TAG_NAMES[tag.Name] and tag.Enabled then
				tag.Enabled = false
				table.insert(hiddenTags, tag)
			end
		end
	else
		for _, tag in hiddenTags do
			if tag.Parent then
				tag.Enabled = true
			end
		end
		table.clear(hiddenTags)
	end
end

local lockReasons: { [string]: boolean } = {}

-- Fige le personnage (une seule fois par personnage) en retenant ses valeurs
local function freeze(humanoid: Humanoid?)
	if not humanoid or (savedMovement and savedMovement.humanoid == humanoid) then
		return
	end
	savedMovement = {
		humanoid = humanoid,
		walkSpeed = humanoid.WalkSpeed,
		jumpHeight = humanoid.JumpHeight,
		jumpPower = humanoid.JumpPower,
	}
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
end

-- Rend ses valeurs au personnage figé. Jamais 0 : une valeur retenue alors qu'il était déjà figé (deux blocages
-- qui se chevauchent à l'arrivée) le laissait immobile pour de bon ; on reprend alors les valeurs par défaut.
local function unfreeze()
	local saved = savedMovement
	savedMovement = nil
	if not saved or not saved.humanoid.Parent then
		return
	end
	local humanoid = saved.humanoid
	humanoid.WalkSpeed = if saved.walkSpeed > 0 then saved.walkSpeed else Balance.Movement.WalkSpeed
	humanoid.JumpHeight = if saved.jumpHeight > 0 then saved.jumpHeight else StarterPlayer.CharacterJumpHeight
	humanoid.JumpPower = if saved.jumpPower > 0 then saved.jumpPower else StarterPlayer.CharacterJumpPower
end
local savedTouchGuiEnabled: boolean? = nil
-- Invites de proximité coupées aussi pendant un combat (FightHudController) : leur touche F volait celle du combat
local promptBlocks: { [string]: boolean } = {}
local function refreshPrompts()
	-- Fenêtre ouverte (boutique, club, réglages…) : sans ça, E lançait une série derrière elle
	ProximityPromptService.Enabled = next(lockReasons) == nil
		and next(promptBlocks) == nil
		and not UIController.IsWindowOpen()
end

function MinigameController.SetPromptsBlocked(blocked: boolean, reason: string)
	promptBlocks[reason] = if blocked then true else nil
	refreshPrompts()
end

function MinigameController.SetGameplayLocked(locked: boolean, reason: string?)
	lockReasons[reason or "Series"] = if locked then true else nil
	local active = next(lockReasons) ~= nil
	local touchGui = player:FindFirstChildOfClass("PlayerGui")
		and player.PlayerGui:FindFirstChild("TouchGui") :: ScreenGui?
	if touchGui then
		-- Toujours rendues à la fin du blocage : retenir leur état laissait le joystick caché pour de bon si une
		-- autre fenêtre l'avait déjà caché au moment du blocage (personnage immobile sur téléphone)
		if active then
			savedTouchGuiEnabled = true
			touchGui.Enabled = false
		elseif savedTouchGuiEnabled ~= nil then
			touchGui.Enabled = true
			savedTouchGuiEnabled = nil
		end
	end
	if active then
		SprintController.SetLocked(true)
	end
	refreshPrompts()
	setWorldTagsHidden(active)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if active then
		freeze(humanoid)
	else
		unfreeze()
	end
	if not active then
		SprintController.SetLocked(false)
	end
end

local function pop(label: TextLabel, text: string, color: Color3)
	label.Text = text
	label.TextColor3 = color
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.3
	TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.3), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
end

-- Le gain confirmé par le serveur s'envole vers le haut (une copie par répétition : ils peuvent se suivre)
local function flyGain(label: TextLabel, text: string, color: Color3)
	local copy = label:Clone()
	copy.Text = text
	copy.TextColor3 = color
	copy.TextTransparency = 0
	copy.TextStrokeTransparency = 0.3
	copy.Parent = label.Parent
	TweenService:Create(copy, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = label.Position - UDim2.fromOffset(0, 70),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(0.75, function()
		copy:Destroy()
	end)
end

-- Envoie une répétition si la cadence locale le permet. Renvoie true si elle a été envoyée.
local function sendRep(quality: string): boolean
	if not current then
		return false
	end
	local now = os.clock()
	-- Même quota que le serveur, avec une marge pour absorber la latence
	local tolerance = Balance.RepIntervalTolerance + 0.05
	local fastest = current.interval / (1 + (current.tempoRamp or 0))
	local allowed = math.floor((now - current.startedAt) / (fastest * tolerance)) + 1
	if current.sent >= allowed or now - current.lastLocalRep < 0.2 then
		return false
	end
	current.lastLocalRep = now
	current.sent += 1
	Remotes.Rep:FireServer(quality)
	pop(current.feedback, Texts.Get(`Minigame.{quality}`), QUALITY_COLORS[quality])
	return true
end

-- Pendant une série, la colonne de gauche (Maison, Flex, Style, Settings) se range : elle ne sert à rien et
-- cachait le personnage (le bouton Stop reste)
-- Plusieurs raisons peuvent se cumuler (série en cours, combat de boss entre deux manches) : la colonne ne revient
-- que quand il n'y en a plus aucune
local SIDE_GUIS = { "Travel", "Emotes", "Menu", "Weekly" }
local sideReasons: { [string]: boolean } = {}
local function setSideButtonsHidden(hidden: boolean, reason: string?)
	sideReasons[reason or "Run"] = if hidden then true else nil
	local anyReason = next(sideReasons) ~= nil
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	for _, name in SIDE_GUIS do
		local sideGui = playerGui and playerGui:FindFirstChild(name)
		if sideGui and sideGui:IsA("ScreenGui") then
			sideGui.Enabled = not anyReason
		end
	end
end

-- Une fenêtre, une série ou une scène bloque-t-elle le jeu en ce moment ?
function MinigameController.IsGameplayLocked(): boolean
	return next(lockReasons) ~= nil
end

function MinigameController.SetSideButtonsHidden(hidden: boolean, reason: string)
	setSideButtonsHidden(hidden, reason)
end

local function closeRun()
	if not current then
		return
	end
	setSideButtonsHidden(false)
	UIController.SetStatsHidden(false, "Run")
	for _, connection in current.connections do
		connection:Disconnect()
	end
	current.minigame:Destroy()
	current.root:Destroy()
	current = nil
end

local function openRun(update)
	closeRun()
	pendingContinue = false
	endPanel.Visible = false

	local module = Minigames:FindFirstChild(update.minigame)
	if not module then
		warn(`[MinigameController] No minigame module named {update.minigame}`)
		Remotes.StopSeries:FireServer()
		return
	end

	if update.kind == "Exercise" then
		lastExerciseId = update.id
	end
	MinigameController.SetGameplayLocked(true)
	setSideButtonsHidden(true)
	UIController.SetStatsHidden(true, "Run")

	-- Le cadre plein écran capte les touches : la caméra ne tourne pas pendant le mini-jeu
	local root = Ui.create("Frame", {
		Name = "Series",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = true,
		Parent = gui,
	})
	local compact = Ui.isPhonePortrait()
	local touchLandscape = UserInputService.TouchEnabled and not compact
	local railWidth = math.min(260, math.floor(root.AbsoluteSize.X * 0.28))
	local railButtonWidth = math.floor((railWidth - 8) / 2)

	if update.titleKey then
		Ui.label({
			Name = "Title",
			AnchorPoint = if touchLandscape then Vector2.zero else Vector2.new(0.5, 0),
			Position = if touchLandscape
				then UDim2.fromOffset(16, 8)
				else UDim2.new(0.5, 0, 0, if compact then 88 else 156),
			Size = if touchLandscape
				then UDim2.fromOffset(railWidth, 32)
				else if compact then UDim2.new(1, -24, 0, 36) else UDim2.fromOffset(520, 40),
			TextColor3 = Color3.fromRGB(255, 220, 120),
			Text = UIController.Resolve({ key = update.titleKey, args = update.titleArgs }),
			Parent = root,
		})
	end
	local counter = Ui.label({
		Name = "Counter",
		AnchorPoint = if touchLandscape then Vector2.zero else Vector2.new(0.5, 0),
		Position = if touchLandscape
			then UDim2.fromOffset(16, 44)
			else UDim2.new(0.5, 0, 0, if compact then 126 else 198),
		Size = if touchLandscape then UDim2.fromOffset(railWidth, 32) else UDim2.fromOffset(200, 40),
		Text = Texts.Get("Minigame.RepCounter", { reps = 0, total = update.total }),
		Parent = root,
	})
	local feedback = Ui.label({
		Name = "Feedback",
		AnchorPoint = if touchLandscape then Vector2.zero else Vector2.new(0.5, 0.5),
		Position = if touchLandscape
			then UDim2.fromOffset(16, 82)
			else UDim2.fromScale(if compact then 0.5 else 0.42, if compact then 0.25 else 0.45),
		Size = if touchLandscape
			then UDim2.fromOffset(railWidth, 44)
			else if compact then UDim2.new(1, -24, 0, 54) else UDim2.fromOffset(420, 80),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Parent = root,
	})
	-- Combo (D49) : grossit et change de couleur à chaque palier, « ON FIRE » au dernier
	local comboLabel = Ui.label({
		Name = "Combo",
		AnchorPoint = if touchLandscape then Vector2.zero else Vector2.new(0.5, 0),
		Position = if touchLandscape
			then UDim2.fromOffset(16, 163)
			else UDim2.new(0.5, 0, 0, if compact then 162 else 240),
		Size = if touchLandscape then UDim2.fromOffset(railWidth, 28) else UDim2.fromOffset(320, 34),
		TextColor3 = COMBO_COLORS[1],
		Text = "",
		Parent = root,
	})
	local gainLabel = Ui.label({
		Name = "Gain",
		AnchorPoint = if touchLandscape then Vector2.zero else Vector2.new(0.5, 0.5),
		Position = if touchLandscape
			then UDim2.fromOffset(16, 128)
			else UDim2.fromScale(if compact then 0.5 else 0.42, if compact then 0.31 else 0.55),
		Size = if touchLandscape then UDim2.fromOffset(railWidth, 32) else UDim2.fromOffset(260, 40),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Parent = root,
	})
	-- Consigne du mini-jeu, toujours visible (une phrase)
	local hint = Ui.label({
		Name = "Hint",
		AnchorPoint = if touchLandscape or compact then Vector2.zero else Vector2.new(0.5, 1),
		Position = if touchLandscape
			then UDim2.fromOffset(16, 196)
			elseif compact then UDim2.fromOffset(12, 198)
			else UDim2.new(0.5, 0, 1, -84),
		Size = if touchLandscape
			then UDim2.fromOffset(railWidth, 56)
			elseif compact then UDim2.new(1, -24, 0, 30)
			else UDim2.fromOffset(600, 34),
		TextWrapped = true,
		Text = Texts.Get(`Minigame.Hint.{update.minigame}`),
		Parent = root,
	})
	hint.TextXAlignment = if touchLandscape then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	local stopButton = Ui.button({
		Name = "Stop",
		AnchorPoint = if touchLandscape
			then Vector2.zero
			else if UserInputService.TouchEnabled then Vector2.new(1, 0) else Vector2.new(0, 1),
		Position = if touchLandscape
			then UDim2.fromOffset(16, 260)
			else if UserInputService.TouchEnabled
				-- Debout : à droite du compteur (il couvrait la consigne)
				then UDim2.new(1, if compact then -12 else -16, 0, if compact then 126 else 80)
				else UDim2.new(0, 16, 1, -16),
		Size = if touchLandscape
			then UDim2.fromOffset(railButtonWidth, 50)
			elseif compact then UDim2.fromOffset(84, 40)
			else UDim2.fromOffset(130, 56),
		BackgroundColor3 = Color3.fromRGB(200, 60, 60),
		Text = Texts.Get("Minigame.Stop"),
		Selectable = false,
		Parent = root,
	})

	-- La série se corse : les fenêtres de notation se resserrent à chaque répétition (D80)
	local baseScale = update.timingScale or 1
	local total = math.max(1, tonumber(update.total) or 1)
	local played = 0
	local minigame
	minigame = require(module :: ModuleScript).new(root, update.interval, function(quality: string)
		if current then
			sendRep(quality)
		end
		played += 1
		if minigame then
			local progress = math.min(played, total - 1) / math.max(1, total - 1)
			minigame.timingScale = baseScale * (1 - Balance.Minigames.SeriesTightening * progress)
			-- Exercices : la cadence accélère doucement, la dernière répétition va (1 + tempoRamp) fois plus vite (D143)
			-- Les fenêtres de notation se mesurent en temps du mini-jeu : on les élargit d'autant pour qu'en vrai elles
			-- ne rétrécissent que du resserrement habituel (D80), pas de l'accélération en plus
			if update.tempoRamp then
				local tempo = 1 + update.tempoRamp * progress
				minigame:SetTempo(tempo)
				minigame.timingScale *= tempo
			end
		end
	end, {
		timingScale = update.timingScale,
		tempoRamp = update.tempoRamp,
		seed = update.seed,
		level = update.level,
		name = update.minigame,
		total = update.total,
	})

	-- Ordinateur : titre, compteur, combo et consignes centrés à gauche du panneau quand il mord sur le milieu de l'écran
	-- (petite fenêtre, duel : la fin des phrases passait sous le panneau)
	local panelLeft: number? = nil
	if not UserInputService.TouchEnabled then
		local panel = minigame.root
		local left = panel and panel.AbsolutePosition.X - root.AbsolutePosition.X or 0
		local half = root.AbsoluteSize.X / 2
		if left > half and left < half + 310 then
			panelLeft = left
			for _, name in { "Title", "Counter", "Combo" } do
				local item = root:FindFirstChild(name) :: GuiObject?
				if item then
					item.Position =
						UDim2.new(0, math.max(left - 280, 270), item.Position.Y.Scale, item.Position.Y.Offset)
				end
			end
			local width = math.min(600, left - 32)
			hint.Size = UDim2.fromOffset(width, 34)
			hint.Position = UDim2.new(0, left - 12 - width / 2, 1, -84)
		end
	end

	-- Au départ, la consigne s'affiche en grand au milieu de l'écran, puis s'efface (elle reste dans la colonne)
	local intro = Ui.label({
		Name = "Intro",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if compact then 0.2 else 0.16),
		-- Ordinateur : assez étroit pour ne pas passer sur l'annonce du mini-jeu, au-dessus de son panneau (à droite)
		Size = if compact
			then UDim2.new(1, -24, 0, 60)
			elseif UserInputService.TouchEnabled then UDim2.new(0.7, 0, 0, 64)
			else UDim2.new(0.38, 0, 0, 84),
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(255, 230, 140),
		TextStrokeTransparency = 0,
		Text = hint.Text,
		ZIndex = 50,
		Parent = root,
	})
	if panelLeft then
		local width = math.min(root.AbsoluteSize.X * 0.38, panelLeft - 32)
		intro.Size = UDim2.fromOffset(width, 84)
		intro.Position = UDim2.new(0, panelLeft - 12 - width / 2, 0.16, 0)
	end
	-- Téléphone couché : entre la colonne d'infos et le panneau du jeu (elle passait sur le titre). Trop étroit : la
	-- consigne de la colonne passe en jaune à la place.
	if touchLandscape then
		local panel = minigame.root
		local left = railWidth + 32
		local right = root.AbsoluteSize.X - 16
		if panel and panel.AbsoluteSize.X < root.AbsoluteSize.X * 0.6 then
			right = panel.AbsolutePosition.X - root.AbsolutePosition.X - 12
		end
		if right - left >= Balance.Minigames.IntroMinWidth then
			intro.Position = UDim2.new(0, (left + right) / 2, 0.16, 0)
			intro.Size = UDim2.fromOffset(right - left, 88)
		else
			intro.Visible = false
		end
	elseif compact then
		-- Téléphone debout : elle couvrait le compteur et Stop, la même phrase est déjà juste dessous
		intro.Visible = false
	end
	if not intro.Visible then
		hint.TextColor3 = intro.TextColor3
		task.delay(Balance.Minigames.AnnounceTime, function()
			hint.TextColor3 = Color3.new(1, 1, 1)
		end)
	end
	task.delay(Balance.Minigames.AnnounceTime, function()
		if intro.Parent then
			TweenService:Create(intro, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.delay(0.45, function()
				intro:Destroy()
			end)
		end
	end)

	-- Cadre « EN FEU » : les bords de l'écran rougeoient tant que le combo est au maximum
	local fire = Ui.create("Frame", {
		Name = "OnFire",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 0,
		Parent = root,
	})
	for _, edge in { { 0, 90 }, { 1, -90 } } do
		Ui.create("Frame", {
			AnchorPoint = Vector2.new(0, edge[1]),
			Position = UDim2.fromScale(0, edge[1]),
			Size = UDim2.fromScale(1, 0.18),
			BackgroundColor3 = Color3.fromRGB(255, 110, 30),
			BorderSizePixel = 0,
			Parent = fire,
		}, {
			Ui.create("UIGradient", {
				Rotation = edge[2],
				Transparency = NumberSequence.new(0.35, 1),
			}),
		})
	end

	local session: Current = {
		kind = update.kind,
		id = update.id,
		total = update.total,
		interval = update.interval,
		tempoRamp = update.tempoRamp,
		minigame = minigame,
		root = root,
		counter = counter,
		feedback = feedback,
		gainLabel = gainLabel,
		comboLabel = comboLabel,
		comboSize = Vector2.new(comboLabel.Size.X.Offset, comboLabel.Size.Y.Offset),
		fire = fire,
		streak = 0,
		lastLocalRep = 0,
		startedAt = os.clock(),
		sent = 0,
		gained = 0,
		connections = {},
	}
	current = session

	-- Boss et duel : arrêter, c'est perdre. Il faut deux appuis (le premier arme le bouton quelques secondes) ; un
	-- exercice ou une aide s'arrête tout de suite, rien n'est perdu.
	local losesOnStop = update.kind == "Boss" or update.kind == "Duel"
	local armedUntil = 0
	local stopSize = stopButton.Size
	local function askStop()
		if not losesOnStop or os.clock() < armedUntil then
			Remotes.StopSeries:FireServer()
			return
		end
		local armed = os.clock() + Balance.Minigames.StopConfirmTime
		armedUntil = armed
		stopButton.Text = Texts.Get("Club.LeaveConfirm")
		if compact then
			-- Téléphone debout : le bouton grandit, la phrase de confirmation y était minuscule
			stopButton.Size = UDim2.fromOffset(112, 52)
		end
		stopButton.BackgroundColor3 = Color3.fromRGB(235, 130, 20)
		task.delay(Balance.Minigames.StopConfirmTime, function()
			if armedUntil == armed and stopButton.Parent then
				armedUntil = 0
				stopButton.Text = Texts.Get("Minigame.Stop")
				stopButton.Size = stopSize
				stopButton.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
			end
		end)
	end
	table.insert(session.connections, stopButton.Activated:Connect(askStop))
	table.insert(
		session.connections,
		UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.ButtonB then
				askStop()
			end
		end)
	)
end

local function showCombo(session: Current, streak: number, combo: number)
	local label = session.comboLabel
	local previous = session.streak
	session.streak = streak
	if streak == 0 then
		session.fire.Visible = false
		if previous >= 5 then
			pop(label, Texts.Get("Minigame.ComboBroken"), Color3.fromRGB(200, 200, 200))
		else
			label.Text = ""
		end
		return
	end
	local tier = if combo >= 2 then 4 elseif combo >= 1.5 then 3 elseif combo > 1 then 2 else 1
	session.fire.Visible = tier == 4
	-- Un nouveau tween annule le fondu de « Combo broken » encore en cours
	TweenService:Create(label, TweenInfo.new(0), { TextTransparency = 0, TextStrokeTransparency = 0.3 }):Play()
	label.TextColor3 = COMBO_COLORS[tier]
	label.Text = if tier == 4
		then `{Texts.Get("Minigame.OnFire")}  {Texts.Get("Minigame.Combo", { multiplier = combo })}`
		elseif combo > 1 then Texts.Get("Minigame.Combo", { multiplier = combo })
		else Texts.Get("Minigame.Streak", { streak = streak })
	-- Le label « saute » à chaque répétition, plus fort quand on passe un palier
	local tierUp = combo > MinigameController.LastCombo
	local grow = if tierUp then 1.5 else 1.15
	local size = session.comboSize
	label.Size = UDim2.fromOffset(size.X * grow, size.Y * grow)
	TweenService:Create(label, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(size.X, size.Y),
	}):Play()
end

local function onRepConfirmed(update)
	if not current then
		return
	end
	current.counter.Text = Texts.Get("Minigame.RepCounter", { reps = update.reps, total = current.total })
	if update.streak then
		showCombo(current, update.streak, update.combo or 1)
		MinigameController.LastCombo = if update.streak == 0 then 1 else update.combo or 1
	end
	if update.gain then
		current.gained += update.gain
		-- Aides : du Cash (rien sur un raté) ; exercices : du Mog
		local isCash = current.kind == "Help"
		if not (isCash and update.gain <= 0) then
			flyGain(
				current.gainLabel,
				Texts.Get(if isCash then "Minigame.GainCash" else "Minigame.Gain", { value = Format.Gain(update.gain) }),
				if isCash then Color3.fromRGB(120, 230, 120) else Color3.fromRGB(255, 255, 255)
			)
		end
	end
end

local function onEnded(update)
	local gained = if current then current.gained else 0
	closeRun()
	-- Les manches de boss et de duel s'enchaînent : c'est BossController / DuelController qui rend la main
	if update.kind == "Boss" or update.kind == "Duel" then
		MinigameController.SetGameplayLocked(false, "Series")
		return
	end
	if (update.kind == "Exercise" or update.kind == "Help") and update.reason == "Completed" then
		continueButton.Visible = update.kind == "Exercise"
		doneButton.Size = if update.kind == "Help" then UDim2.new(1, -32, 0, 60) else UDim2.new(0.5, -24, 0, 60)
		if update.kind == "Help" then
			-- Aide : le Cash vraiment versé (bonus sans faute compris), ou rien si tout est raté
			local cash = update.cash or 0
			endLabel.Text = if cash > 0
				then Texts.Get(if update.flawless then "Help.CompleteFlawless" else "Help.Complete", { cash = cash })
				else Texts.Get("Help.CompleteNothing")
		else
			endLabel.Text = Texts.Get("Series.Complete", { mog = Format.Gain(gained) })
		end
		-- Le gain s'envole vers le compteur (D84) : billets pour une aide, muscles pour une série
		if update.kind == "Help" and (update.cash or 0) > 0 then
			UIController.FlyToCounter("Cash")
		elseif update.kind == "Exercise" and gained > 0 then
			UIController.FlyToCounter("Mog")
		end
		local grade = update.grade
		gradeLabel.Text = grade or "-"
		gradeLabel.TextColor3 = GRADE_COLORS[grade] or GRADE_COLORS.C
		starsLabel.Text = string.rep("★", GRADE_STARS[grade] or 0) .. string.rep("☆", 3 - (GRADE_STARS[grade] or 0))
		accuracyLabel.Text = if update.score
			then Texts.Get("Series.Accuracy", { score = update.score })
			else Texts.Get("Series.NoGrade")
		if update.newRecord then
			recordLabel.Text = Texts.Get("Series.NewRecord")
			recordLabel.TextColor3 = GRADE_COLORS.S
		elseif update.record then
			recordLabel.Text = Texts.Get("Series.Record", { record = update.record })
			recordLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
		else
			recordLabel.Text = ""
		end
		-- Maîtrise : l'XP gagné défile dans la barre (rien pour une aide)
		MasteryController.ShowEnd(if update.kind == "Exercise" then update.mastery else nil)
		endPanel.Visible = true
		-- La note tombe avec un rebond
		gradeLabel.Size = UDim2.fromOffset(170, 170)
		TweenService:Create(gradeLabel, TweenInfo.new(0.45, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(110, 110),
		}):Play()
		return
	end
	if update.reason == "TooFar" then
		UIController.Toast(Texts.Get("Series.TooFar"))
	end
	MinigameController.SetGameplayLocked(false)
end

-- L'écran de fin de série est affiché (la bulle du Coach attend : elle couvrait ses boutons)
function MinigameController.IsEndShown(): boolean
	return endPanel ~= nil and endPanel.Visible
end

local function buildGui()
	gui = Ui.create("ScreenGui", { Name = "Minigame", ResetOnSpawn = false })

	endPanel = Ui.create("Frame", {
		Name = "EndPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = if Ui.isPhonePortrait() then UDim2.new(1, -20, 0, END_HEIGHT) else UDim2.fromOffset(440, END_HEIGHT),
		BackgroundColor3 = Color3.fromRGB(20, 20, 20),
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = gui,
	}, { Ui.corner(UDim.new(0, 16)) })
	Ui.watchViewport(function()
		endPanel.Size = if Ui.isPhonePortrait()
			then UDim2.new(1, -20, 0, END_HEIGHT)
			else UDim2.fromOffset(440, END_HEIGHT)
	end)
	Ui.fitToScreen(endPanel, 24)

	-- Note (S/A/B/C) à gauche, détails à droite
	gradeLabel = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(80, 68),
		Size = UDim2.fromOffset(110, 110),
		Text = "",
		Parent = endPanel,
	})
	starsLabel = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(80, 120), -- au-dessus de la barre de maîtrise (y = 150)
		Size = UDim2.fromOffset(130, 26),
		TextColor3 = Color3.fromRGB(255, 210, 60),
		Parent = endPanel,
	})
	endLabel = Ui.label({
		Position = UDim2.fromOffset(160, 18),
		Size = UDim2.new(1, -176, 0, 50),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = endPanel,
	})
	accuracyLabel = Ui.label({
		Position = UDim2.fromOffset(160, 74),
		Size = UDim2.new(1, -176, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(220, 220, 230),
		Parent = endPanel,
	})
	recordLabel = Ui.label({
		Position = UDim2.fromOffset(160, 110),
		Size = UDim2.new(1, -176, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = endPanel,
	})

	-- Barre de maîtrise de la machine (D139) : sous la note, sur toute la largeur
	MasteryController.MountEndBar(endPanel, UDim2.fromOffset(16, 150), UDim2.new(1, -32, 0, 42))

	continueButton = Ui.button({
		Name = "Continue",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.new(0.5, -24, 0, 60),
		BackgroundColor3 = Color3.fromRGB(60, 170, 80),
		Text = Texts.Get("Series.Continue"),
		Parent = endPanel,
	})
	doneButton = Ui.button({
		Name = "Done",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0.5, -24, 0, 60),
		BackgroundColor3 = Color3.fromRGB(90, 90, 90),
		Text = Texts.Get("Series.Done"),
		Parent = endPanel,
	})

	continueButton.Activated:Connect(function()
		endPanel.Visible = false
		if not lastExerciseId then
			MinigameController.SetGameplayLocked(false)
			return
		end
		pendingContinue = true
		Remotes.StartSeries:FireServer(lastExerciseId)
		-- Si le serveur refuse (joueur trop loin…), on rend la main au joueur
		task.delay(2, function()
			if pendingContinue then
				pendingContinue = false
				MinigameController.SetGameplayLocked(false)
			end
		end)
	end)
	Ui.markModal(endPanel, continueButton)
	Ui.onBack(doneButton, function()
		endPanel.Visible = false
		MinigameController.SetGameplayLocked(false)
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
end

-- Cadre du mini-jeu en cours (nil hors run) : les coups spéciaux des boss le font bouger (BossSpecials)
function MinigameController.CurrentRoot(): Frame?
	return current and current.root
end

-- Partie de l'écran que le mini-jeu laisse libre (D86), pour que la caméra y place la scène (CameraFraming) : entre
-- la colonne d'infos (téléphone en paysage) et le panneau du jeu, ou au-dessus d'un panneau large (portrait, Beats).
-- En pixels de l'écran (l'interface est décalée de la barre du haut de Roblox).
local RAIL_ITEMS = { "Title", "Counter", "Feedback", "Combo", "Gain", "Hint", "Stop" }
local function freeArea(): (Vector2?, Vector2?)
	local session = current
	local camera = workspace.CurrentCamera
	if not session or not session.root.Parent or not camera then
		return nil
	end
	local view = camera.ViewportSize
	local inset = GuiService:GetGuiInset()
	local low, high = Vector2.new(0, inset.Y), view
	-- Colonne d'infos collée au bord gauche (téléphone en paysage seulement)
	local railRight = 0
	local rail = UserInputService.TouchEnabled and not Ui.isPhonePortrait()
	for _, name in if rail then RAIL_ITEMS else {} do
		local item = session.root:FindFirstChild(name)
		if item and item:IsA("GuiObject") and item.Visible then
			local left = item.AbsolutePosition.X + inset.X
			local right = left + item.AbsoluteSize.X
			if left < view.X * 0.1 and right < view.X * 0.45 then
				railRight = math.max(railRight, right)
			end
		end
	end
	if railRight > 0 then
		low = Vector2.new(railRight + 8, low.Y)
	else
		-- Ordinateur, portrait : titre et compteur en haut, consigne en bas, au milieu de l'écran
		for _, name in { "Title", "Counter", "Combo", "Hint" } do
			local item = session.root:FindFirstChild(name)
			if item and item:IsA("GuiObject") and item.Visible then
				local top = item.AbsolutePosition.Y + inset.Y
				local bottom = top + item.AbsoluteSize.Y
				if bottom < view.Y * 0.45 then
					low = Vector2.new(low.X, math.max(low.Y, bottom + 4))
				elseif top > view.Y * 0.7 then
					high = Vector2.new(high.X, math.min(high.Y, top - 4))
				end
			end
		end
	end
	local labelTop = low.Y
	-- Panneau du mini-jeu : à droite, ou large en bas
	local panel = session.minigame and session.minigame.root
	if panel and panel:IsA("GuiObject") and panel.Parent then
		local position = panel.AbsolutePosition + inset
		local size = panel.AbsoluteSize
		if size.X > view.X * 0.5 then
			high = Vector2.new(high.X, math.min(high.Y, position.Y - 8))
		elseif position.X > view.X * 0.4 then
			high = Vector2.new(math.min(high.X, position.X - 8), high.Y)
		end
	end
	-- Trop peu de place sous le titre (portrait) : la scène passe derrière le titre plutôt que de rapetisser
	if high.Y - low.Y < view.Y * 0.3 and labelTop > inset.Y then
		low = Vector2.new(low.X, inset.Y)
	end
	return low, high
end

function MinigameController.Init(controllers)
	SettingsController = controllers.SettingsController
	MinigameKit.SetSettingsGetter(SettingsController.Get)
	MinigameKit.SetRepListener(controllers.ActivityController.LocalRep)
	MinigameKit.SetSoundPlayer(controllers.SoundController.Play)
	SprintController = controllers.SprintController
	UIController = controllers.UIController
	MasteryController = controllers.MasteryController
end

function MinigameController.Start()
	CameraFraming.SetFreeArea(freeArea)
	UIController.OnStatsHiddenChanged(refreshPrompts)
	buildGui()

	-- Un nouveau personnage (mort, respawn) repart avec ses valeurs par défaut ; si un blocage est en cours (fenêtre,
	-- cinématique à l'arrivée), il est figé à son tour (avant : l'ancien souvenir était effacé et le personnage
	-- restait figé à 0 après la fermeture)
	player.CharacterAdded:Connect(function(character)
		savedMovement = nil
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid and player.Character == character and next(lockReasons) ~= nil then
			freeze(humanoid)
		end
	end)

	Remotes.SeriesUpdate.OnClientEvent:Connect(function(update)
		if update.state == "Started" then
			openRun(update)
		elseif update.state == "Rep" then
			onRepConfirmed(update)
		elseif update.state == "Ended" then
			onEnded(update)
		end
	end)
end

return MinigameController
