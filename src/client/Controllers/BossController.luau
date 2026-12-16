-- Boss côté client : fenêtre de défi (prêt / trop tôt, perte annoncée), puis la mise en scène du Mog-off (D50) :
-- - présentation : bandeau VS (toi contre le boss, sa réplique), compte à rebours 3-2-1-MOG! ;
-- - caméra de duel qui cadre le joueur et le boss (à gauche du mini-jeu) ;
-- - jauge de Mog en direct (toi contre lui) et pastilles des manches gagnées / perdues ;
-- - annonce de chaque manche (« plus rapide »), le boss qui nargue ou panique selon le score ;
-- - « MOGGED! » géant à la victoire, avant les récompenses. Défaite automatique : le joueur s'envole.
-- - coup spécial du boss pendant la dernière manche (BossSpecials : il gêne la lecture, jamais les règles) ;
-- - sortie du boss : vaincu, il s'envole en tournoyant (la caméra le suit) ; vainqueur, il se gonfle et nargue.
-- Le serveur décide de tout (BossService) ; ici, on met en scène.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local BossFights = require(ReplicatedStorage.Shared.Config.BossFights)
local Ascension = require(ReplicatedStorage.Shared.Config.Ascension)
local Format = require(ReplicatedStorage.Shared.Format)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BossSpecials = require(script.Parent.Parent.BossSpecials)
local BossScene = require(script.Parent.Parent.BossFights.Scene)
local CameraFraming = require(script.Parent.Parent.CameraFraming)
local Ui = require(script.Parent.Parent.Ui)

local GOLD = Color3.fromRGB(255, 210, 60)
local RED = Color3.fromRGB(230, 60, 60)
local GREEN = Color3.fromRGB(90, 220, 90)
local METER_WIDTH = 420 -- jauge toi / boss : largeur maximale et hauteur (pixels)
local METER_HEIGHT = 24
local BOSS_SPOT_TAG = "BossSpot"

local player = Players.LocalPlayer

local UIController
local MinigameController
local CutsceneController
local SettingsController

local gui: ScreenGui
local panel: Frame
local titleLabel: TextLabel
local lineLabel: TextLabel
local infoLabel: TextLabel
local primaryButton: TextButton
local secondaryButton: TextButton
local onPrimary: (() -> ())? = nil

-- Mise en scène du combat
local vsBand: Frame
local vsBossLabel: TextLabel
local vsYouLabel: TextLabel
local vsLineLabel: TextLabel
local bigLabel: TextLabel -- compte à rebours, annonces de manche, MOGGED!
local subLabel: TextLabel
local meter: Frame
local meterFill: Frame
local meterYou: TextLabel
local meterBoss: TextLabel
local pips: { Frame } = {}
local pipsFrame: Frame
local fight: { bossId: string, rounds: number, results: { boolean } }? = nil

local specialGui: ScreenGui
local stopSpecial: (() -> ())? = nil

-- Fin du dernier combat encore à l'écran (caméra, puis panneau du résultat) : pas de nouveau défi avant, sinon le
-- résultat en retard effaçait la fenêtre de défi ou la présentation du combat suivant
local resultUntil = 0
local ANSWER_TIMEOUT = 5 -- secondes sans réponse du serveur à un défi avant de rendre la main au joueur
local challenge = 0

local BossController = {}

-- Pendant le combat, l'écran est au duel : le panneau Mog / Cash et l'objectif laissent la place aux annonces
local function setFightLayout(active: boolean)
	UIController.SetStatsHidden(active, "Fight")
	MinigameController.SetSideButtonsHidden(active, "Fight")
end

local function hidePanel()
	panel.Visible = false
	onPrimary = nil
	-- Fenêtre de résultat remplacée par un nouveau défi puis refusée : Mog, Cash et menu restaient cachés
	if not fight then
		setFightLayout(false)
	end
end

-- Affiche le panneau. secondaryText = nil : un seul bouton.
local function showPanel(title: string, line: string, info: string, primaryText: string, secondaryText: string?)
	titleLabel.Text = title
	lineLabel.Text = line
	infoLabel.Text = info
	primaryButton.Text = primaryText
	secondaryButton.Visible = secondaryText ~= nil
	secondaryButton.Text = secondaryText or ""
	primaryButton.Size = if secondaryText then UDim2.new(0.5, -24, 0, 60) else UDim2.new(1, -32, 0, 60)
	panel.Visible = true
end

local function bossName(bossId: string): string
	return Texts.Get(`Boss.{bossId}`)
end

-- Le modèle du boss affronté : le PNJ de l'emplacement de ce boss le plus proche du joueur
local function bossModel(bossId: string): Model?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local folder = workspace:FindFirstChild("Npcs")
	if not root or not folder then
		return nil
	end
	local best, bestDistance = nil, math.huge
	for _, spot in CollectionService:GetTagged(BOSS_SPOT_TAG) do
		if spot:IsA("BasePart") and spot:GetAttribute("BossId") == bossId then
			local distance = (spot.Position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = spot, distance
			end
		end
	end
	if not best then
		return nil
	end
	local model, modelDistance = nil, 15
	for _, candidate in folder:GetChildren() do
		if candidate:IsA("Model") then
			local distance = (candidate:GetPivot().Position - best.Position).Magnitude
			if distance < modelDistance then
				model, modelDistance = candidate, distance
			end
		end
	end
	return model
end

-- Grand texte au centre : apparaît en grossissant, puis s'efface
local function shout(text: string, color: Color3, sub: string?, hold: number?)
	bigLabel.Text = text
	bigLabel.TextColor3 = color
	subLabel.Text = sub or ""
	for _, label in { bigLabel, subLabel } do
		label.TextTransparency = 0
		label.TextStrokeTransparency = 0.2
	end
	bigLabel.Size = UDim2.fromScale(0.9, 0.24)
	TweenService:Create(bigLabel, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(0.7, 0.16),
	}):Play()
	local fade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, hold or 0.7)
	for _, label in { bigLabel, subLabel } do
		TweenService:Create(label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end
end

-- Bulle au-dessus du boss (il nargue ou panique)
local function bossSays(bossId: string, key: string)
	local model = bossModel(bossId)
	local adornee = model
		and (model.PrimaryPart or model:FindFirstChild("Head") or model:FindFirstChildWhichIsA("BasePart"))
	if not adornee or not Texts.Has(key) then
		return
	end
	local old = adornee:FindFirstChild("BossTaunt")
	if old then
		old:Destroy()
	end
	local bubble = Ui.create("BillboardGui", {
		Name = "BossTaunt",
		Size = UDim2.fromScale(12, 3),
		StudsOffsetWorldSpace = Vector3.new(0, (adornee :: BasePart).Size.Y / 2 + 3, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Adornee = adornee,
		Parent = player:WaitForChild("PlayerGui"),
	})
	Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = bubble,
	}, {
		Ui.corner(UDim.new(0.3, 0)),
		Ui.stroke(Color3.fromRGB(30, 30, 30), 3, 0),
		Ui.label({
			Position = UDim2.fromScale(0.05, 0.1),
			Size = UDim2.fromScale(0.9, 0.8),
			TextColor3 = Color3.fromRGB(30, 30, 30),
			TextStrokeTransparency = 1,
			TextWrapped = true,
			Text = Texts.Get(key),
		}),
	})
	task.delay(3, function()
		bubble:Destroy()
	end)
end

-- Caméra de duel : le joueur et le boss de profil, dans la partie de l'écran que le mini-jeu laisse libre (D86).
-- Caméra stable (CameraFraming.Follow) : le boss est mesuré UNE fois au début (il se gonfle à chaque pose : la
-- caméra ne doit pas zoomer et dézoomer avec lui). Plan fixe (D102) : elle ne suit pas les mouvements des manches
-- et ne change d'angle que si l'écran tourne.
local stopFollow: (() -> ())? = nil
local function startDuelCamera(bossId: string)
	local model = bossModel(bossId)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not model or not character or not root then
		return
	end
	local base, height = CutsceneController.Measure(model)
	local bossTop = base + Vector3.new(0, height, 0)
	local bossMid = base + Vector3.new(0, height * 0.5, 0)
	local bossHalf = 0
	if model.PrimaryPart then
		bossHalf = math.max(model.PrimaryPart.Size.X, model.PrimaryPart.Size.Z) / 2
	end
	-- Ce qui doit être visible : le joueur en entier, le boss en entier (sommet, milieu, pieds, côtés), les accessoires
	-- du duel (corde, miroirs, oreillers…)
	-- Contrôle de visibilité et estompage (plusieurs fois par seconde) : quelques points seulement
	local function bodyPoints(): { Vector3 }
		local list = CameraFraming.BodyPoints(character :: Model)
		table.insert(list, bossTop)
		table.insert(list, bossMid)
		table.insert(list, base + Vector3.new(0, 0.6, 0))
		return list
	end
	local function points(): { Vector3 }
		local props = {}
		local folder = workspace:FindFirstChild("BossFight_" .. player.UserId)
		if folder then
			table.insert(props, folder)
		end
		local list = CameraFraming.SubjectPoints(character :: Model, props, 0.6)
		table.insert(list, bossTop + Vector3.new(0, 0.5, 0))
		table.insert(list, bossMid)
		table.insert(list, base + Vector3.new(0, 0.2, 0))
		local flat = (bossMid - (character :: Model):GetPivot().Position) * Vector3.new(1, 0, 1)
		local across = if flat.Magnitude > 0.1 then Vector3.new(0, 1, 0):Cross(flat.Unit) else Vector3.xAxis
		table.insert(list, bossMid + across * bossHalf)
		table.insert(list, bossMid - across * bossHalf)
		return list
	end
	stopFollow = CameraFraming.Follow({
		anchor = function()
			return if root.Parent then root.Position else nil
		end,
		plan = function()
			local you = root.Position
			local axis = Vector3.new(base.X - you.X, 0, base.Z - you.Z)
			local gap = math.max(axis.Magnitude, 6)
			axis = if axis.Magnitude > 0.1 then axis.Unit else Vector3.xAxis
			local side = Vector3.new(0, 1, 0):Cross(axis)
			local top = math.max(height, 6)
			local center = Vector3.new((you.X + base.X) / 2, base.Y + top * 0.45, (you.Z + base.Z) / 2)
			-- Recul : les deux combattants côte à côte, le plus grand en entier
			local distance = math.max(gap * 1.3, top * 1.6) + 6
			-- Profil pur d'abord (les deux combattants face à face, bien de côté), puis de légers décalages
			local steps = { { 0, 0.15 }, { 15, 0.2 }, { -15, 0.2 }, { 35, 0.3 }, { -35, 0.3 }, { 0, 0.8 } }
			local directions = CameraFraming.Around(side, distance, 1.5, 1, steps)
			for _, direction in CameraFraming.Around(-side, distance, 1.5, 1, steps) do
				table.insert(directions, direction)
			end
			return CameraFraming.Frame(center, directions, { model }, points(), 8)
		end,
		points = bodyPoints,
		ignore = function()
			return { model }
		end,
		enterTime = 0.8,
		fixed = true, -- plan fixe de côté pendant tout le combat (demande d'Antoine, D102)
	})
end

local function stopDuelCamera()
	if stopFollow then
		stopFollow()
		stopFollow = nil
	end
end

-- Jauge retournée : le joueur (or) à droite, le boss (rouge) à gauche
local meterFlipped = false
local function setMeterSide(flipped: boolean)
	if flipped == meterFlipped then
		return
	end
	meterFlipped = flipped
	meterFill.AnchorPoint = if flipped then Vector2.new(1, 0) else Vector2.zero
	meterFill.Position = if flipped then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0)
	meterYou.AnchorPoint = if flipped then Vector2.new(1, 0) else Vector2.zero
	meterYou.Position = if flipped then UDim2.new(1, -10, 0, 2) else UDim2.fromOffset(10, 2)
	meterYou.TextXAlignment = if flipped then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	meterBoss.AnchorPoint = if flipped then Vector2.zero else Vector2.new(1, 0)
	meterBoss.Position = if flipped then UDim2.fromOffset(10, 2) else UDim2.new(1, -10, 0, 2)
	meterBoss.TextXAlignment = if flipped then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
end

local function setMeter(score: number, opponent: number)
	local total = score + opponent
	local share = if total > 0 then score / total else 0.5
	TweenService:Create(meterFill, TweenInfo.new(0.25), { Size = UDim2.fromScale(share, 1) }):Play()
	meterYou.Text = `{Texts.Get("Boss.You")} {score}`
	meterBoss.Text = `{opponent}`
end

local function renderPips()
	if not fight then
		return
	end
	for _, pip in pips do
		pip:Destroy()
	end
	table.clear(pips)
	for round = 1, fight.rounds do
		local result = fight.results[round]
		local pip = Ui.create("Frame", {
			Size = UDim2.fromOffset(METER_HEIGHT - 10, METER_HEIGHT - 10),
			ZIndex = 3,
			BackgroundColor3 = if result == true
				then GREEN
				elseif result == false then RED
				else Color3.fromRGB(70, 70, 80),
			LayoutOrder = round,
			Parent = pipsFrame,
		}, { Ui.corner(UDim.new(1, 0)), Ui.stroke(Color3.new(1, 1, 1), 1.5, 0.2) })
		table.insert(pips, pip)
	end
end

local function endSpecial()
	if stopSpecial then
		stopSpecial()
		stopSpecial = nil
	end
end

-- Dernière manche : le boss sort son coup spécial dès que le mini-jeu est à l'écran
local function startSpecial(bossId: string)
	endSpecial()
	-- Réglage « effets d'écran » coupé : l'annonce reste, la perturbation non
	if not BossSpecials.Has(bossId) or not SettingsController.Get("ScreenFx") then
		return
	end
	task.spawn(function()
		local waited = 0
		while waited < 3 and not MinigameController.CurrentRoot() do
			waited += task.wait(0.05)
		end
		local root = MinigameController.CurrentRoot()
		if root and fight and fight.bossId == bossId then
			stopSpecial = BossSpecials.Start(bossId, root, specialGui)
		end
	end)
end

-- Le joueur est déjà reparti dans une série, une aide ou un duel : le résultat s'affiche en message court, ni fenêtre
-- par-dessus le mini-jeu, ni caméra sur le boss
local function showLateResult(text: string): boolean
	if not (player:GetAttribute("InRun") or player:GetAttribute("InDuel")) then
		return false
	end
	setFightLayout(false)
	UIController.Toast(text, 3.5)
	return true
end

local function endPresentation(keepLayout: boolean?)
	endSpecial()
	if not keepLayout then
		setFightLayout(false)
	end
	fight = nil
	meter.Visible = false
	vsBand.Visible = false
	stopDuelCamera()
end

-- Sortie du boss : le serveur l'anime pour tout le monde (vaincu, il s'envole en tournoyant ; vainqueur, il se
-- gonfle). Ici, la caméra filme la scène : elle suit le boss qui s'envole, ou s'approche de lui qui nargue.
local function filmBoss(bossId: string, duration: number, onDone: (() -> ())?)
	local model = bossModel(bossId)
	local camera = workspace.CurrentCamera
	if not model or not camera then
		return
	end
	local base, size = CutsceneController.Measure(model)
	local eye = camera.CFrame.Position
	CameraFraming.CancelReturn()
	camera.CameraType = Enum.CameraType.Scriptable
	local t0 = os.clock()
	local connection
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		connection:Disconnect()
		camera.CameraType = Enum.CameraType.Custom
		if onDone then
			onDone()
		end
	end
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - t0) / duration
		local target = if model.Parent then model:GetPivot().Position else base
		-- Recul progressif pour garder le boss dans le cadre pendant qu'il monte
		local wanted = CFrame.lookAt(eye + Vector3.new(0, size * 0.2 * math.min(t, 1), 0), target)
		camera.CFrame = camera.CFrame:Lerp(wanted, 0.25)
		if t >= 1 then
			finish()
		end
	end)
	-- Même si l'image se fige, la caméra revient au joueur
	task.delay(duration + 0.5, finish)
end

local function onBossPrompt(info)
	if os.clock() < resultUntil then
		return
	end
	local name = bossName(info.bossId)
	local required =
		Texts.Get("Boss.Required", { required = Format.Short(info.mogRequired), mog = Format.Short(info.mog) })
	-- Drip de la tenue portée (D111) : rappelé seulement s'il compte
	if (info.drip or 0) > 0 then
		required = `{required}\n{Texts.Get("Boss.Drip", { percent = Format.Gain(info.drip * 100) })}`
	end
	local line = Texts.Get(`BossLine.{info.bossId}`)
	MinigameController.SetGameplayLocked(true, "Boss")

	local function confirm()
		hidePanel()
		challenge += 1
		local sent = challenge
		Remotes.ChallengeBoss:FireServer(info.bossId)
		task.delay(ANSWER_TIMEOUT, function()
			if challenge == sent then
				challenge += 1
				MinigameController.SetGameplayLocked(false, "Boss")
			end
		end)
	end

	-- Colisée du Pump (D94) : l'enjeu est du Mog, même en revanche
	local mogLoss = Format.Short(info.mogLoss or 0)
	local ascension = if typeof(info.ascension) == "table" then info.ascension else nil
	if info.beaten and info.arena and ascension and ascension.ready then
		-- D139 : le prochain cran d'Ascension est ouvert, la revanche devient « Ascension N »
		local level = ascension.level
		local per = Ascension.PerLevel
		local lines = {
			Texts.Get("Ascension.Open", { level = level, rule = Texts.Get(`Ascension.Rule.{level}`) }),
			Texts.Get("Ascension.Harder", {
				hp = math.round(per.BossHealth * level * 100),
				damage = math.round(per.Damage * level * 100),
			}),
			if (info.mogLoss or 0) > 0
				then Texts.Get("Ascension.Loss", { mog = mogLoss })
				else Texts.Get("Ascension.NoLoss"),
		}
		showPanel(
			Texts.Get("Ascension.PanelTitle", { level = level }),
			line,
			table.concat(lines, "\n"),
			Texts.Get("Ascension.Fight"),
			Texts.Get("Boss.Later")
		)
	elseif info.beaten and info.arena then
		local rematch = Texts.Get("Boss.RematchArena", { mog = mogLoss })
		-- D139 : le prochain cran d'Ascension et son seuil (ou le dernier cran atteint)
		if ascension and ascension.max then
			rematch = `{rematch}\n{Texts.Get("Ascension.Max")}`
		elseif ascension then
			local locked = Texts.Get("Ascension.Locked", {
				level = ascension.level,
				required = Format.Short(ascension.mogRequired),
				mog = Format.Short(info.mog),
			})
			rematch = `{rematch}\n{locked}`
		end
		showPanel(name, line, rematch, Texts.Get("Boss.Fight"), Texts.Get("Boss.Later"))
	elseif info.beaten then
		showPanel(name, line, Texts.Get("Boss.Rematch"), Texts.Get("Boss.Fight"), Texts.Get("Boss.Later"))
	elseif info.practice then
		showPanel(name, line, Texts.Get("Boss.Practice"), Texts.Get("Boss.Fight"), Texts.Get("Boss.Later"))
	elseif info.ready and info.arena and info.season then
		local ready = Texts.Get("Boss.ReadyRink", { mog = mogLoss, cash = info.cashLoss })
		showPanel(name, line, `{required}\n{ready}`, Texts.Get("Boss.Fight"), Texts.Get("Boss.Later"))
	elseif info.ready and info.arena then
		local ready = Texts.Get("Boss.ReadyArena", { mog = mogLoss })
		showPanel(name, line, `{required}\n{ready}`, Texts.Get("Boss.Fight"), Texts.Get("Boss.Later"))
	elseif info.ready then
		local ready = Texts.Get("Boss.Ready", { mog = mogLoss, cash = info.cashLoss })
		showPanel(name, line, `{required}\n{ready}`, Texts.Get("Boss.Fight"), Texts.Get("Boss.Later"))
	elseif info.blockingBossId then
		local warning = Texts.Get(
			"Boss.NotReadyFuture",
			{ boss = bossName(info.blockingBossId), mog = mogLoss, cash = info.cashLoss }
		)
		showPanel(name, line, `{required}\n{warning}`, Texts.Get("Boss.FightAnyway"), Texts.Get("Boss.Later"))
	else
		local warning = Texts.Get("Boss.NotReady", { mog = mogLoss, cash = info.cashLoss })
		showPanel(name, line, `{required}\n{warning}`, Texts.Get("Boss.FightAnyway"), Texts.Get("Boss.Later"))
	end
	onPrimary = confirm
end

-- Le joueur se fait « mogger » d'un regard : il s'envole en arrière
local function launchPlayer()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local back = -root.CFrame.LookVector
	root.AssemblyLinearVelocity = back * 60 + Vector3.new(0, 70, 0)
	root.AssemblyAngularVelocity = Vector3.new(8, 4, 0)
end

-- Présentation : bandeau VS, réplique du boss, puis 3-2-1-MOG! calé sur la durée annoncée par le serveur
local function intro(bossId: string, duration: number)
	vsBossLabel.Text = bossName(bossId)
	vsYouLabel.Text = `{Texts.Get("Boss.You")} - {player.DisplayName}`
	vsLineLabel.Text = Texts.Get(`BossLine.{bossId}`)
	vsBand.Visible = true
	vsBand.Position = UDim2.fromScale(-1, 0.3)
	TweenService:Create(vsBand, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(0, 0.3),
	}):Play()
	local countStart = math.max(duration - 3.4, 0.5)
	task.delay(countStart - 0.3, function()
		vsBand.Visible = false
	end)
	for k, text in { "3", "2", "1" } do
		task.delay(countStart + (k - 1) * 0.8, function()
			if fight and fight.bossId == bossId then
				shout(text, Color3.new(1, 1, 1), nil, 0.25)
			end
		end)
	end
	task.delay(countStart + 2.4, function()
		if fight and fight.bossId == bossId then
			shout(Texts.Get("Boss.Go"), GOLD, nil, 0.4)
		end
	end)
end

local function onBossUpdate(update)
	challenge += 1 -- le serveur a répondu
	if update.state == "Refused" then
		if not fight then
			hidePanel()
			MinigameController.SetGameplayLocked(false, "Boss")
		end
	elseif update.state == "FightStarted" then
		hidePanel()
		fight = { bossId = update.bossId, rounds = update.rounds or 3, results = {} }
		setFightLayout(true)
		-- La jauge toi / boss n'apparaît que pendant les manches (mini-jeu lancé), voir SeriesUpdate plus bas
		meter.Visible = false
		setMeter(0, 0)
		renderPips()
		intro(update.bossId, update.intro or 4)
		-- Entrée en scène (D53, calmée en D102) : plan en contre-plongée sur le boss qui avance à peine, il se gonfle,
		-- puis on passe au duel. Elle tient dans le temps de présentation du serveur ; la passer ne fait qu'avancer la caméra de duel.
		local model = bossModel(update.bossId)
		if model then
			local base, size, front = CutsceneController.Measure(model)
			local face = base + Vector3.new(0, size * 0.75, 0)
			local radius = size * 1.3 + 4
			local function around(angle: number, height: number): CFrame
				local offset = CFrame.fromAxisAngle(Vector3.new(0, 1, 0), angle):VectorToWorldSpace(front) * radius
				return CFrame.lookAt(face + offset + Vector3.new(0, height, 0), face)
			end
			CutsceneController.Play({
				{
					from = around(math.rad(20), -size * 0.3),
					to = around(math.rad(26), -size * 0.25),
					duration = 2.2,
					onStart = function()
						local scale = model:GetScale()
						model:ScaleTo(scale * 1.2)
						task.wait(0.6)
						if model.Parent then
							model:ScaleTo(scale)
						end
					end,
				},
			}, function()
				if fight and fight.bossId == update.bossId then
					startDuelCamera(update.bossId)
				end
			end, true)
		else
			startDuelCamera(update.bossId)
		end
	elseif update.state == "RoundStart" then
		setMeter(0, 0)
		if update.round > 1 then
			local final = update.round == update.rounds
			shout(
				if final then Texts.Get("Boss.FinalRound") else Texts.Get("Boss.RoundBanner", { round = update.round }),
				if final then RED else GOLD,
				Texts.Get("Boss.RoundFaster"),
				0.9
			)
			-- Dernière manche : annonce du coup spécial, puis l'effet pendant toute la manche
			if final and BossSpecials.Has(update.bossId) then
				task.delay(1.3, function()
					if fight and fight.bossId == update.bossId then
						shout(
							Texts.Get(`BossSpecial.{update.bossId}`),
							RED,
							Texts.Get(`BossSpecial.{update.bossId}.Hint`),
							1
						)
					end
				end)
				startSpecial(update.bossId)
			end
		end
	elseif update.state == "Live" then
		setMeter(update.score, update.opponent)
		BossScene.SetScores(player, update.score, update.opponent)
	elseif update.state == "RoundResult" then
		endSpecial()
		if fight then
			fight.results[update.round] = update.won
			renderPips()
		end
		setMeter(update.score, update.opponent)
		BossScene.SetScores(player, update.score, update.opponent, update.won)
		-- Le score dit clairement qui est qui (D88)
		shout(
			Texts.Get(if update.won then "Boss.RoundWonShort" else "Boss.RoundLostShort"),
			if update.won then GREEN else RED,
			Texts.Get(
				"Boss.Scoreboard",
				{ score = update.score, opponent = update.opponent, boss = bossName(update.bossId) }
			),
			1
		)
		bossSays(update.bossId, `BossTaunt.{update.bossId}.{if update.won then "Behind" else "Ahead"}`)
	elseif update.state == "Arena" or update.state == "ArenaBusy" then
		-- Dernier boss : le combat se joue au Colisée (PumpGodController) ; ou la piste est prise
		hidePanel()
		MinigameController.SetGameplayLocked(false, "Boss")
		if update.state == "ArenaBusy" then
			UIController.Toast(Texts.Get(if update.season then "Boss.RinkBusy" else "Boss.ArenaBusy"), 3)
		end
	elseif update.state == "Mogged" then
		hidePanel()
		MinigameController.SetGameplayLocked(false, "Boss")
		launchPlayer()
		UIController.Toast(Texts.Get("Boss.Mogged", { mog = Format.Short(update.mog or 0), cash = update.cash }), 3.5)
	elseif update.state == "Victory" then
		-- Results are informational: movement resumes without waiting for the OK button.
		MinigameController.SetGameplayLocked(false, "Series")
		MinigameController.SetGameplayLocked(false, "Boss")
		shout(Texts.Get("Boss.MoggedStamp"), GOLD, bossName(update.bossId), 1.2)
		-- La caméra du duel filme d'abord la fin du duel (BossFights, D85), puis suit le boss qui s'envole
		local outro = BossFights.FinishTime
		resultUntil = os.clock() + outro + 1.6
		task.delay(outro, function()
			endPresentation(true)
			if player:GetAttribute("InRun") or player:GetAttribute("InDuel") then
				return
			end
			filmBoss(update.bossId, 1.5, function()
				shout("✦", GOLD, nil, 0.3)
			end)
		end)
		local name = bossName(update.bossId)
		task.delay(outro + 1.6, function()
			if
				showLateResult(
					Texts.Get(if update.firstWin then "Boss.Victory" else "Boss.RematchWon", { boss = name })
				)
			then
				return
			end
			if update.firstWin then
				-- Boss de saison (D140) : pas de nouveau stade, la récompense de la saison à la place
				local lines = {
					if update.season
						then Texts.Get(`Season.Reward.{update.bossId}`)
						else Texts.Get("Boss.NewStage", { stage = Texts.Get(`Stage.{update.stageId}`) }),
					Texts.Get("Boss.RewardCash", { cash = update.cash }),
				}
				if update.styleItem then
					table.insert(lines, Texts.Get("Boss.RewardItem", { item = Texts.Get(`Style.{update.styleItem}`) }))
				end
				showPanel(
					Texts.Get(if update.bought then "Boss.VictoryBought" else "Boss.Victory", { boss = name }),
					"",
					table.concat(lines, "\n"),
					Texts.Get("Boss.Ok")
				)
			else
				showPanel(Texts.Get("Boss.RematchWon", { boss = name }), "", "", Texts.Get("Boss.Ok"))
			end
			onPrimary = function()
				hidePanel()
				setFightLayout(false)
				MinigameController.SetGameplayLocked(false, "Boss")
			end
		end)
	elseif update.state == "Defeat" then
		-- Results are informational: movement resumes without waiting for the OK button.
		MinigameController.SetGameplayLocked(false, "Series")
		MinigameController.SetGameplayLocked(false, "Boss")
		bossSays(update.bossId, `BossTaunt.{update.bossId}.Ahead`)
		local text = if (update.cash or 0) > 0 or (update.mog or 0) > 0
			then Texts.Get(
				"Boss.Defeat",
				{ boss = bossName(update.bossId), mog = Format.Short(update.mog or 0), cash = update.cash }
			)
			else Texts.Get("Boss.DefeatRematch", { boss = bossName(update.bossId) })
		-- La caméra du duel filme d'abord la fin du duel (BossFights, D85)
		resultUntil = os.clock() + BossFights.FinishTime
		task.delay(BossFights.FinishTime, function()
			endPresentation(true)
			if showLateResult(text) then
				return
			end
			filmBoss(update.bossId, 1.4)
			showPanel(bossName(update.bossId), "", text, Texts.Get("Boss.Ok"))
			onPrimary = function()
				hidePanel()
				setFightLayout(false)
				MinigameController.SetGameplayLocked(false, "Boss")
			end
		end)
	elseif update.state == "Aborted" then
		endPresentation()
		hidePanel()
		MinigameController.SetGameplayLocked(false, "Boss")
		UIController.Toast(Texts.Get("Boss.Aborted"))
	end
end

local function buildGui()
	gui = Ui.create("ScreenGui", { Name = "Boss", ResetOnSpawn = false, DisplayOrder = 5 })
	-- Effets des coups spéciaux : au-dessus du mini-jeu, sous les annonces du combat
	specialGui = Ui.create("ScreenGui", {
		Name = "BossSpecial",
		ResetOnSpawn = false,
		DisplayOrder = 3,
		IgnoreGuiInset = true,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Bandeau VS de la présentation
	vsBand = Ui.create("Frame", {
		Name = "Vs",
		Position = UDim2.fromScale(0, 0.3),
		Size = UDim2.new(1, 0, 0, 150),
		BackgroundColor3 = Color3.fromRGB(15, 10, 25),
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = gui,
	}, { Ui.stroke(GOLD, 3, 0) })
	vsYouLabel = Ui.label({
		Position = UDim2.fromScale(0.04, 0.12),
		Size = UDim2.fromScale(0.36, 0.5),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
		Parent = vsBand,
	})
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.05),
		Size = UDim2.fromScale(0.16, 0.6),
		TextColor3 = GOLD,
		Text = Texts.Get("Boss.Vs"),
		Parent = vsBand,
	})
	vsBossLabel = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.96, 0.12),
		Size = UDim2.fromScale(0.36, 0.5),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = RED,
		Parent = vsBand,
	})
	vsLineLabel = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(0.8, 0, 0, 30),
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(220, 220, 230),
		Parent = vsBand,
	})

	-- Grands textes (compte à rebours, manches, MOGGED!)
	bigLabel = Ui.label({
		Name = "Big",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.42, 0.4),
		Size = UDim2.fromScale(0.7, 0.16),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 10,
		Parent = gui,
	})
	subLabel = Ui.label({
		Name = "Sub",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.42, 0.49),
		Size = UDim2.fromScale(0.5, 0.06),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 10,
		Parent = gui,
	})

	-- Jauge de Mog : toi (or, à gauche) contre le boss (rouge, à droite), et les manches
	-- Fine et en haut de la partie de l'écran que le mini-jeu laisse libre (D87) : elle ne couvre ni le panneau du
	-- jeu ni les combattants (la caméra leur garde la place en dessous). Placée à chaque image (placeMeter).
	meter = Ui.create("Frame", {
		Name = "Meter",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(METER_WIDTH, METER_HEIGHT),
		BackgroundColor3 = RED,
		Visible = false,
		Parent = gui,
	}, {
		Ui.corner(UDim.new(1, 0)),
		Ui.stroke(Color3.new(1, 1, 1), 2, 0),
	})
	meterFill = Ui.create("Frame", {
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = GOLD,
		Parent = meter,
	}, { Ui.corner(UDim.new(1, 0)) })
	meterYou = Ui.label({
		Position = UDim2.fromOffset(10, 2),
		Size = UDim2.new(0.33, -10, 1, -4),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 2,
		Parent = meter,
	})
	meterBoss = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 2),
		Size = UDim2.new(0.33, -10, 1, -4),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 2,
		Parent = meter,
	})
	-- Manches : petites pastilles au milieu de la jauge
	pipsFrame = Ui.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.3, 0, 1, -8),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = meter,
	}, {
		Ui.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	panel = Ui.panel({
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(1, -20, 0, 300),
		Visible = false,
		Parent = gui,
	})
	-- Largeur de l'écran, plafonnée : suit le téléphone qu'on tourne
	Ui.create("UISizeConstraint", { MaxSize = Vector2.new(520, 300), Parent = panel })
	Ui.fitToScreen(panel, 40)
	titleLabel = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(16, 14),
		Size = UDim2.new(1, -32, 0, 44),
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Parent = panel,
	})
	lineLabel = Ui.label({
		Name = "Line",
		Position = UDim2.fromOffset(16, 62),
		Size = UDim2.new(1, -32, 0, 30),
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(220, 220, 230),
		Parent = panel,
	})
	infoLabel = Ui.label({
		Name = "Info",
		Position = UDim2.fromOffset(16, 98),
		Size = UDim2.new(1, -32, 0, 100),
		Parent = panel,
	})
	primaryButton = Ui.button({
		Name = "Primary",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.new(0.5, -24, 0, 60),
		BackgroundColor3 = Color3.fromRGB(220, 120, 30),
		Parent = panel,
	})
	secondaryButton = Ui.button({
		Name = "Secondary",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0.5, -24, 0, 60),
		BackgroundColor3 = Color3.fromRGB(90, 90, 90),
		Parent = panel,
	})

	primaryButton.Activated:Connect(function()
		if onPrimary then
			onPrimary()
		end
	end)
	Ui.markModal(panel, primaryButton)
	Ui.onBack(secondaryButton, function()
		hidePanel()
		MinigameController.SetGameplayLocked(false, "Boss")
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
end

function BossController.Init(controllers)
	UIController = controllers.UIController
	MinigameController = controllers.MinigameController
	CutsceneController = controllers.CutsceneController
	SettingsController = controllers.SettingsController
end

function BossController.Start()
	buildGui()
	Remotes.BossPrompt.OnClientEvent:Connect(onBossPrompt)
	Remotes.BossUpdate.OnClientEvent:Connect(onBossUpdate)
	-- Jauge toi / boss : visible seulement pendant que le mini-jeu de la manche tourne (D82)
	Remotes.SeriesUpdate.OnClientEvent:Connect(function(update)
		if update.kind ~= "Boss" then
			return
		end
		if update.state == "Started" then
			meter.Visible = fight ~= nil
		elseif update.state == "Ended" then
			meter.Visible = false
		end
		CameraFraming.SetTopReserve(if meter.Visible then METER_HEIGHT + 14 else 0)
	end)
	-- La jauge suit la zone libre de l'écran (téléphone tourné, panneau large…)
	RunService.RenderStepped:Connect(function()
		if not meter.Visible then
			-- Jauge cachée (fin du combat) : la caméra récupère toute la zone libre
			CameraFraming.SetTopReserve(0)
			return
		end
		local low, high = CameraFraming.InterfaceArea()
		local inset = GuiService:GetGuiInset()
		local width = math.clamp(high.X - low.X - 24, 160, METER_WIDTH)
		meter.Position = UDim2.fromOffset((low.X + high.X) / 2 - inset.X, low.Y - inset.Y + 6)
		meter.Size = UDim2.fromOffset(width, METER_HEIGHT)
		-- Côtés : le joueur est-il à droite du boss à l'écran ? La jauge se retourne pour coller à la scène (D88)
		local camera = workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local model = fight and bossModel(fight.bossId)
		local bossPart = model and model.PrimaryPart
		if camera and root and bossPart then
			local you = camera:WorldToViewportPoint(root.Position)
			local them = camera:WorldToViewportPoint(bossPart.Position)
			setMeterSide(you.X > them.X)
		end
	end)
	-- Série, duel ou autre combat (Colisée, patinoire) commencé avec la fenêtre de résultat encore ouverte : elle se
	-- ferme (elle couvrait le jeu)
	for _, name in { "InRun", "InFight", "InDuel" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if player:GetAttribute(name) and not fight and panel.Visible then
				hidePanel()
			end
		end)
	end
	player.CharacterAdded:Connect(function()
		if fight then
			endPresentation()
		end
	end)
end

return BossController
