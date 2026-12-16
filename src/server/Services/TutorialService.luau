-- Tutoriel et conseils du mentor (étape 5, D29).
-- - Tutoriel des 5 premières minutes (Config/Tutorial.luau) : une étape à la fois, validée par un événement du jeu
--   (série terminée, aide réussie, boutique ouverte, boss battu). Quittable (bouton « Passer »), rejouable (le
--   mentor le relance). Les joueurs qui ont déjà progressé ne le voient pas d'office.
-- - Le tutoriel (et l'intro de Muscle City) attend que le joueur ait créé son personnage (LookService, D55).
-- - Conseils : la première fois qu'on ouvre chaque boutique, et à chaque nouveau stade (ce qui se débloque,
--   le prochain boss). Le mentor parle via le remote MentorSay ; on ne répète jamais un conseil déjà donné.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage.Shared.Config.Balance)
local Exercises = require(ReplicatedStorage.Shared.Config.Exercises)
local Helps = require(ReplicatedStorage.Shared.Config.Helps)
local Stages = require(ReplicatedStorage.Shared.Config.Stages)
local Tutorial = require(ReplicatedStorage.Shared.Config.Tutorial)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Throttle = require(script.Parent.Parent.Throttle)
local Analytics = require(script.Parent.Parent.Analytics)

local DataService

local INTRO_TIMEOUT = 25 -- secondes : on lance le tutoriel même si le client n'a pas signalé la fin de l'intro

local waitingIntro: { [Player]: boolean } = {}

local TutorialService = {}

local function say(player: Player, key: string, args: { [string]: any }?)
	Remotes.MentorSay:FireClient(player, { key = key, args = args })
end

local function send(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	Remotes.Tutorial:FireClient(player, {
		step = data.Tutorial.Step,
		total = #Tutorial.Steps,
		done = data.Tutorial.Done,
	})
end

-- Le mentor annonce l'étape en cours
local function announce(player: Player)
	local data = DataService.Get(player)
	local step = data and not data.Tutorial.Done and Tutorial.Steps[data.Tutorial.Step]
	if step then
		say(player, `Tutorial.{step.id}.Say`)
	end
	send(player)
end

-- Conseil donné une seule fois (mémorisé dans la sauvegarde)
local function tip(player: Player, key: string, args: { [string]: any }?)
	local data = DataService.Get(player)
	if not data or data.Tips[key] then
		return
	end
	data.Tips[key] = true
	say(player, `Mentor.Tip.{key}`, args)
end

-- Nouveau stade : ce qui vient de se débloquer, et le prochain boss
local function stageUp(player: Player, stageIndex: number)
	local stage = Stages.List[stageIndex]
	if not stage then
		return
	end
	say(player, "Mentor.StageUp", { stage = { key = `Stage.{stage.id}` } })
	local exerciseIds = {}
	for id, exercise in Exercises do
		if exercise.requiredStage == stageIndex then
			table.insert(exerciseIds, id)
		end
	end
	table.sort(exerciseIds)
	for _, id in exerciseIds do
		say(player, "Mentor.UnlockExercise", { exercise = { key = `Exercise.{id}` } })
	end
	local helpIds = {}
	for id, help in Helps do
		if help.requiredStage == stageIndex then
			table.insert(helpIds, id)
		end
	end
	table.sort(helpIds)
	for _, id in helpIds do
		say(player, "Mentor.UnlockHelp", { npc = { key = `Npc.{Helps[id].npc}` } })
	end
	local boss = stage.boss
	if boss and not boss.comingSoon then
		say(player, "Mentor.NextBoss", { boss = { key = `Boss.{boss.id}` }, mog = boss.mogRequired })
	end
end

-- Étapes déjà accomplies qu'on ne peut plus refaire (Kevin battu avant son étape, ou tutoriel rejoué) : sautées. Sans
-- cela le tutoriel ne finirait jamais, et les duels resteraient fermés
local function skipBeaten(player: Player, data: any)
	local step = Tutorial.Steps[data.Tutorial.Step]
	while step and step.event == "BossBeaten" and step.arg and data.BossesBeaten[step.arg] == true do
		data.Tutorial.Step += 1
		step = Tutorial.Steps[data.Tutorial.Step]
	end
	if not step and not data.Tutorial.Done then
		data.Tutorial.Done = true
		Analytics.Step(player, data, "TutorialDone")
	end
end

-- Un événement du jeu : fait avancer le tutoriel, et déclenche les conseils
function TutorialService.OnEvent(player: Player, event: string, arg: any)
	local data = DataService.Get(player)
	if not data then
		return
	end
	if not data.Tutorial.Done then
		local step = Tutorial.Steps[data.Tutorial.Step]
		if step and step.event == event and (step.arg == nil or step.arg == arg) then
			data.Tutorial.Step += 1
			skipBeaten(player, data)
			if data.Tutorial.Done then
				say(player, "Tutorial.Done")
				send(player)
			else
				announce(player)
			end
		end
	end
	if event == "ShopOpened" and typeof(arg) == "string" then
		tip(player, `Shop.{arg}`)
	elseif event == "StageUp" and typeof(arg) == "number" then
		stageUp(player, arg)
	end
end

-- Relance le tutoriel depuis le début (le mentor le propose)
function TutorialService.Restart(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	data.Tutorial.Step = 1
	data.Tutorial.Done = false
	announce(player)
end

local function onAction(player: Player, action: unknown)
	local data = DataService.Get(player)
	if not data then
		return
	end
	if action == "Skip" and not data.Tutorial.Done then
		data.Tutorial.Done = true
		Analytics.Event(player, "TutorialSkipped", data.Tutorial.Step)
		send(player)
	end
end

local function begin(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	if data.Tutorial.Done then
		send(player)
		return
	end
	-- Nouveau joueur : intro de Muscle City d'abord (une seule fois), puis le mentor lance le tutoriel quand elle
	-- est finie ou passée (ou au bout de INTRO_TIMEOUT si le client ne répond pas)
	if not data.Tips.Intro then
		data.Tips.Intro = true
		waitingIntro[player] = true
		task.delay(2, function()
			if player.Parent then
				Remotes.Cutscene:FireClient(player, { kind = "Intro" })
			end
		end)
		task.delay(INTRO_TIMEOUT, function()
			if waitingIntro[player] and player.Parent then
				waitingIntro[player] = nil
				announce(player)
			end
		end)
		return
	end
	-- Laisse le temps au client d'afficher le jeu avant la première réplique
	task.delay(3, function()
		if player.Parent then
			announce(player)
		end
	end)
end

local function onPlayerLoaded(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	-- Joueur qui a déjà progressé (avant l'arrivée du tutoriel) : il n'en a pas besoin
	if not data.Tutorial.Done and data.Tutorial.Step == 1 and (data.Stage > 1 or data.Mog > 0) then
		data.Tutorial.Done = true
	end
	if not data.Tutorial.Done then
		skipBeaten(player, data)
	end
	-- Personnage pas encore créé : le menu de création s'ouvre d'abord, la suite vient après (LookCreated)
	if not (data.Look and data.Look.Created) then
		send(player)
		return
	end
	begin(player)
end

-- Le joueur vient de valider son personnage pour la première fois (LookService) : intro, puis tutoriel
function TutorialService.LookCreated(player: Player)
	begin(player)
end

function TutorialService.Init(services)
	DataService = services.DataService
end

function TutorialService.Start()
	DataService.PlayerLoaded:Connect(onPlayerLoaded)
	Remotes.TutorialAction.OnServerEvent:Connect(onAction)
	Remotes.CutsceneDone.OnServerEvent:Connect(function(player, kind)
		if kind == "Intro" and waitingIntro[player] then
			waitingIntro[player] = nil
			announce(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		waitingIntro[player] = nil
	end)
	Remotes.RequestStats.OnServerEvent:Connect(Throttle.Wrap(Balance.RemoteThrottle.RequestStats, send))
	for _, player in Players:GetPlayers() do
		if DataService.Get(player) then
			task.spawn(onPlayerLoaded, player)
		end
	end
end

return TutorialService
