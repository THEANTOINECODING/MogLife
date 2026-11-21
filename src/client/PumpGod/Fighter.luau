-- Le combattant du Dieu du Pump animé (D138, demande d'Antoine : « il faudrait que le personnage soit animé quand il
-- fait des actions »). Calculé chez chaque client proche, à partir des messages du serveur : rien ne se réplique.
-- Pendant les manches, un geste par action, posé par-dessus l'animation de Roblox (le haut du corps seulement : on
-- peut marcher et esquiver en même temps) :
--   Jab (gauche, droite), Power (uppercut du 3e coup en rythme), Parry (revers qui renvoie le javelot),
--   Pick (accroupi, ramasse le disque), Throw (lance le disque d'au-dessus de la tête), Beam (rayon de Mog, paumes en
--   avant), Hit (touché : rejeté en arrière), Roll (bras repliés pendant la roulade) ;
--   et deux poses tenues : Carry (disque au-dessus de la tête) et Charge (double biceps qui tremble de plus en plus).
-- Pendant la finale (suplex), le corps entier : prêt au combat, accroupi pour agripper, soulève en trois poussées
-- (les jambes poussent à chaque cran), bras verrouillés au-dessus de la tête, lancer explosif puis double biceps ;
-- écrasé quand le dieu lui retombe dessus.
--   Fighter.Init(ActivityController)
--   Fighter.Play(player, kind)        geste (manches)
--   Fighter.Hold(player, kind?)       pose tenue (Carry, Charge) ; nil = la lâcher
--   Fighter.Finale(player, state?)    state() -> { phase, k, heaveAt, missAt, throwAt, shoveAt } ; nil = fini
--   Fighter.Step()                    à chaque image, avant le dieu (il se pose dans les mains du combattant)
--   Fighter.Hands(player)             milieu des deux mains (monde), ou nil
--   Fighter.Face(player, at)          tourne son propre personnage vers un point (avant de frapper)
--   Fighter.Release(player)           rend la main à Roblox

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PumpGod = require(ReplicatedStorage.Shared.Config.PumpGod)
local Rig = require(script.Parent.Parent.Activities.Rig)

local MOVES = PumpGod.Moves
-- Articulations du haut du corps (gestes des manches, par-dessus la marche de Roblox)
local UPPER = {
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
}
-- Gestes qui prennent aussi les jambes (le temps de s'accroupir)
local FULL_BODY = { Pick = true }

export type FinaleState = {
	phase: string,
	k: number, -- hauteur du dieu (0 à genoux, 1 au-dessus de la tête)
	heaveAt: number, -- os.clock() de la dernière poussée réussie
	missAt: number, -- os.clock() du dernier lancer raté (il retombe)
	throwAt: number, -- os.clock() du lancer réussi
	shoveAt: number, -- os.clock() du dernier anneau raté (il est repoussé)
}

type Actor = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	rig: Rig.Rig,
	m: Rig.Measures,
	move: { kind: string, start: number, side: number }?,
	hold: { kind: string, start: number }?,
	holdWeight: number,
	lastHold: { kind: string, start: number }, -- dernière pose tenue (elle s'efface en douceur après)
	finale: (() -> FinaleState)?,
	lastStep: number,
	hands: Vector3?,
	jabSide: number,
}

local Fighter = {}

local actors: { [Player]: Actor } = {}
local ActivityController

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end

-- Bosse de 0 à 1 puis 0 entre `from` et `to` (part du geste)
local function bump(k: number, from: number, to: number): number
	if k <= from or k >= to then
		return 0
	end
	return math.sin((k - from) / (to - from) * math.pi)
end

local function actorOf(player: Player): Actor?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local actor = actors[player]
	if actor and actor.character == character then
		return actor
	end
	local rig = Rig.new(character)
	if not rig then
		return nil
	end
	actor = {
		player = player,
		character = character,
		humanoid = humanoid,
		rig = rig,
		m = rig:Measure(humanoid),
		move = nil,
		hold = nil,
		holdWeight = 0,
		lastHold = { kind = "Carry", start = os.clock() },
		finale = nil,
		lastStep = os.clock(),
		hands = nil,
		jabSide = 1,
	}
	actors[player] = actor
	return actor
end

local function setBusy(actor: Actor, busy: boolean)
	if ActivityController then
		ActivityController.SetBusy(actor.player, busy)
	end
end

local function release(actor: Actor)
	-- L'animation de Roblox réécrit ces articulations à l'image suivante
	for _, joint in actor.rig.joints do
		joint.instance.Transform = CFrame.identity
	end
	actor.rig:Clear()
	setBusy(actor, false)
	actors[actor.player] = nil
end

function Fighter.Init(activityController)
	ActivityController = activityController
end

function Fighter.Play(player: Player, kind: string)
	local actor = actorOf(player)
	if not actor or actor.finale then
		return
	end
	local side = 1
	if kind == "Jab" then
		actor.jabSide = -actor.jabSide
		side = actor.jabSide
	end
	actor.move = { kind = kind, start = os.clock(), side = side }
	setBusy(actor, true)
end

function Fighter.Hold(player: Player, kind: string?)
	local actor = if kind then actorOf(player) else actors[player]
	if not actor then
		return
	end
	if kind then
		if not actor.hold or actor.hold.kind ~= kind then
			actor.hold = { kind = kind, start = os.clock() }
			actor.lastHold = actor.hold :: any
		end
		setBusy(actor, true)
	else
		actor.hold = nil
	end
end

function Fighter.Finale(player: Player, state: (() -> FinaleState)?)
	if state then
		local actor = actorOf(player)
		if actor then
			actor.finale = state
			actor.move, actor.hold = nil, nil
			setBusy(actor, true)
		end
	else
		local actor = actors[player]
		if actor then
			release(actor)
		end
	end
end

function Fighter.Release(player: Player)
	local actor = actors[player]
	if actor then
		release(actor)
	end
end

function Fighter.Hands(player: Player): Vector3?
	local actor = actors[player]
	return actor and actor.hands
end

-- Tourne son propre personnage vers un point (le serveur ne décide que de la position ; l'orientation est libre)
function Fighter.Face(player: Player, at: Vector3)
	if player ~= Players.LocalPlayer then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local flat = Vector3.new(at.X, root.Position.Y, at.Z)
	if (flat - root.Position).Magnitude > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
end

-- ------------------------------------------------------------------ poses
-- Point du corps dans le repère du personnage : x à droite, y hauteur au-dessus du sol, z vers l'avant
local function bodyPoint(actor: Actor, root: CFrame, x: number, y: number, z: number): Vector3
	local above = actor.rig.root.Size.Y / 2 + actor.humanoid.HipHeight
	return root.Position + root.RightVector * x + root.UpVector * (y - above) + root.LookVector * z
end

type Pose = {
	waist: CFrame,
	neck: CFrame,
	left: Vector3, -- main gauche (x, y, z dans le repère du personnage, en mesures du corps)
	right: Vector3,
	dip: number, -- abaissement du bassin (part de la hauteur de hanche) : jambes fléchies (corps entier)
	elbowsOut: number, -- coudes écartés (0 : vers le bas et l'arrière, 1 : sur les côtés)
}

-- Mains : (x en largeur d'épaules, y en longueurs de bras au-dessus de l'épaule, z en longueurs de bras devant)
local function hand(actor: Actor, x: number, y: number, z: number): Vector3
	local m = actor.m
	return Vector3.new(x * m.shoulderWidth, m.shoulderHeight + y * m.armLength, z * m.armLength)
end

local function guard(actor: Actor, side: number): Vector3
	return hand(actor, side * 0.32, 0.12, 0.45)
end

local function rest(actor: Actor): Pose
	return {
		waist = CFrame.identity,
		neck = CFrame.identity,
		left = hand(actor, -0.75, -0.95, 0.05),
		right = hand(actor, 0.75, -0.95, 0.05),
		dip = 0,
		elbowsOut = 0,
	}
end

local function doubleBiceps(actor: Actor, pump: number): Pose
	return {
		waist = CFrame.Angles(0.1, 0, 0),
		neck = CFrame.Angles(0.12, 0, 0),
		left = hand(actor, -1.15, 0.42 + pump, 0.05),
		right = hand(actor, 1.15, 0.42 + pump, 0.05),
		dip = 0.06,
		elbowsOut = 1,
	}
end

-- Geste des manches à l'instant k (0 à 1 de sa durée)
local function movePose(actor: Actor, kind: string, k: number, side: number, t: number): Pose
	local pose = rest(actor)
	if kind == "Jab" then
		-- Garde, coup droit qui part de la poitrine (le buste tourne avec), retour en garde
		local strike = smooth(k / 0.3) * (1 - smooth((k - 0.45) / 0.55))
		local wind = bump(k, 0, 0.3)
		local punching = hand(actor, side * 0.1, 0.05, 1.25)
		local arm = guard(actor, side):Lerp(punching, strike)
		pose.waist = CFrame.Angles(-0.12 * strike, side * (0.45 * strike - 0.2 * wind), 0)
		if side > 0 then
			pose.right, pose.left = arm, guard(actor, -1)
		else
			pose.left, pose.right = arm, guard(actor, 1)
		end
	elseif kind == "Power" then
		-- Uppercut : il plonge, puis le poing droit remonte jusqu'au ciel
		local load = smooth(k / 0.3)
		local up = smooth((k - 0.28) / 0.22) * (1 - smooth((k - 0.7) / 0.3))
		local low = hand(actor, 0.35, -0.55, 0.35)
		local high = hand(actor, 0.12, 0.95, 0.55)
		pose.right = guard(actor, 1):Lerp(low, load * (1 - up)):Lerp(high, up)
		pose.left = guard(actor, -1)
		pose.waist = CFrame.Angles(-0.3 * load * (1 - up) + 0.22 * up, 0.35 * up - 0.25 * load * (1 - up), 0)
		pose.neck = CFrame.Angles(0.3 * up, 0, 0)
	elseif kind == "Parry" then
		-- Revers : le bras droit part de l'épaule gauche et balaie vers l'avant à droite
		local swing = smooth((k - 0.1) / 0.35)
		local back = 1 - smooth((k - 0.6) / 0.4)
		local from = hand(actor, -0.45, 0.1, 0.5)
		local to = hand(actor, 1.1, 0.25, 0.7)
		pose.right = from:Lerp(to, swing):Lerp(rest(actor).right, 1 - back)
		pose.left = guard(actor, -1)
		pose.waist = CFrame.Angles(0, (0.35 - 0.8 * swing) * back, 0)
	elseif kind == "Pick" then
		-- S'accroupit, les deux mains au sol devant lui, et se relève
		local down = bump(k, 0, 1) ^ 0.7
		pose.dip = 0.45 * down
		pose.waist = CFrame.Angles(-0.55 * down, 0, 0)
		pose.left = rest(actor).left:Lerp(hand(actor, -0.25, -1.35, 0.6), down)
		pose.right = rest(actor).right:Lerp(hand(actor, 0.25, -1.35, 0.6), down)
	elseif kind == "Throw" then
		-- Disque au-dessus de la tête, armé en arrière, puis lancé de toutes ses forces devant lui
		local snap = smooth((k - 0.15) / 0.25)
		local back = 1 - smooth((k - 0.6) / 0.4)
		local over = hand(actor, 0.3, 0.9, -0.35)
		local release_ = hand(actor, 0.2, 0.15, 1.15)
		pose.left = over:Lerp(release_, snap) * Vector3.new(-1, 1, 1)
		pose.right = over:Lerp(release_, snap)
		pose.left = rest(actor).left:Lerp(pose.left, back)
		pose.right = rest(actor).right:Lerp(pose.right, back)
		pose.waist = CFrame.Angles((0.25 - 0.6 * snap) * back, 0, 0)
	elseif kind == "Beam" then
		-- Paumes en avant, le rayon le repousse un peu en arrière
		local push = smooth(k / 0.15) * (1 - smooth((k - 0.7) / 0.3))
		pose.left = rest(actor).left:Lerp(hand(actor, -0.15, 0.1, 1.2), push)
		pose.right = rest(actor).right:Lerp(hand(actor, 0.15, 0.1, 1.2), push)
		pose.waist = CFrame.Angles(0.15 * push + math.sin(t * 50) * 0.02 * push, 0, 0)
	elseif kind == "Hit" then
		-- Rejeté en arrière, bras qui volent, tête qui part
		local jolt = (1 - smooth(k)) ^ 1.5
		pose.waist = CFrame.Angles(0.4 * jolt, 0.15 * jolt * side, 0)
		pose.neck = CFrame.Angles(0.35 * jolt, 0, 0)
		pose.left = rest(actor).left:Lerp(hand(actor, -1.3, 0.3, -0.2), jolt)
		pose.right = rest(actor).right:Lerp(hand(actor, 1.3, 0.3, -0.2), jolt)
	elseif kind == "Roll" then
		-- Bras repliés contre les genoux
		local tuck = bump(k, 0, 1)
		pose.left = rest(actor).left:Lerp(hand(actor, -0.2, -0.75, 0.55), tuck)
		pose.right = rest(actor).right:Lerp(hand(actor, 0.2, -0.75, 0.55), tuck)
		pose.waist = CFrame.Angles(-0.5 * tuck, 0, 0)
	end
	return pose
end

local function holdPose(actor: Actor, kind: string, held: number, t: number): Pose
	if kind == "Carry" then
		-- Disque tenu au-dessus de la tête, qui pèse (petit rebond)
		local bob = math.sin(t * 5) * 0.03
		local pose = rest(actor)
		pose.left = hand(actor, -0.38, 0.92 + bob, 0.1)
		pose.right = hand(actor, 0.38, 0.92 + bob, 0.1)
		pose.waist = CFrame.Angles(0.08, 0, 0)
		return pose
	end
	-- Charge : double biceps qui tremble de plus en plus
	local shake = math.min(held / PumpGod.Sacred.Charge, 1)
	local pose = doubleBiceps(actor, math.sin(t * 7) * 0.04)
	local tremble = math.sin(t * 47) * 0.025 * shake
	pose.waist = pose.waist * CFrame.Angles(tremble, 0, tremble * 0.5)
	pose.left += Vector3.new(0, math.sin(t * 53) * 0.05 * shake, 0)
	pose.right += Vector3.new(0, math.sin(t * 59) * 0.05 * shake, 0)
	return pose
end

-- Finale : pose selon la phase et la hauteur du dieu
local function finalePose(actor: Actor, s: FinaleState, t: number): Pose
	local clock = os.clock()
	local breath = math.sin(t * 3) * 0.03
	if s.phase == "Throw" then
		local e = clock - s.throwAt
		if e > MOVES.ThrowFlex then
			-- Double biceps de vainqueur pendant que le dieu monte au ciel
			local pose = doubleBiceps(actor, math.sin(t * 6) * 0.05)
			pose.neck = CFrame.Angles(0.45, 0, 0)
			return pose
		end
		-- Il se ramasse (les bras plient), puis explose vers le haut, bras tendus vers le ciel
		local load = bump(e, 0, 0.3)
		local burst = smooth((e - 0.2) / 0.2)
		local pose = rest(actor)
		pose.dip = 0.35 * load
		pose.left = hand(actor, -0.4, 0.75 - 0.35 * load + 0.3 * burst, 0.1 + 0.4 * burst)
		pose.right = hand(actor, 0.4, 0.75 - 0.35 * load + 0.3 * burst, 0.1 + 0.4 * burst)
		pose.waist = CFrame.Angles(-0.2 * load + 0.3 * burst, 0, 0)
		pose.neck = CFrame.Angles(0.4 * burst, 0, 0)
		return pose
	end
	if s.phase == "Fall" then
		-- Écrasé : le dieu lui retombe dessus, il plie sous le poids, puis se redresse en le tenant
		local e = math.clamp((clock - s.missAt) / PumpGod.Finale.FallTime, 0, 1)
		local crush = (1 - smooth(e)) ^ 0.7
		local pose = rest(actor)
		pose.dip = lerp(0.3, 0.55, crush)
		pose.waist = CFrame.Angles(-0.25 - 0.35 * crush, 0, 0)
		pose.left = hand(actor, -0.3, lerp(-0.25, 0.2, crush), 0.55)
		pose.right = hand(actor, 0.3, lerp(-0.25, 0.2, crush), 0.55)
		pose.neck = CFrame.Angles(-0.3 * crush, 0, 0)
		return pose
	end
	if s.phase == "Intro" or s.phase == "Grip" then
		-- Prêt à agripper : accroupi, bras ouverts devant lui ; repoussé quand l'anneau est raté
		local crouch = if s.phase == "Grip" then 1 else 0.4
		local shove = (1 - smooth((clock - s.shoveAt) / 0.6)) ^ 1.5
		local sway = math.sin(t * 2.4) * 0.04
		local pose = rest(actor)
		pose.dip = 0.32 * crouch - 0.1 * shove
		pose.waist = CFrame.Angles(-0.35 * crouch + breath + 0.45 * shove, sway, 0)
		pose.left = hand(actor, -0.7 - 0.5 * shove, -0.25 + 0.4 * shove, 0.85 - 0.6 * shove)
		pose.right = hand(actor, 0.7 + 0.5 * shove, -0.25 + 0.4 * shove, 0.85 - 0.6 * shove)
		pose.neck = CFrame.Angles(0.15 * crouch, 0, 0)
		return pose
	end
	-- Agrippé (Lift, Aim) : les mains suivent le dieu, de la taille (Hug) jusqu'au-dessus de la tête (1)
	local hug = PumpGod.Finale.Hug
	local lift = math.clamp((s.k - hug) / (1 - hug), 0, 1)
	local arc = math.sin(lift * math.pi) * 0.35
	local y = lerp(-0.3, 0.95, smooth(lift))
	local z = lerp(0.55, 0.08, lift) + arc
	-- Poussée : les jambes plongent puis poussent (bosse sur MOVES.Heave secondes)
	local heave = math.clamp((clock - s.heaveAt) / MOVES.Heave, 0, 1)
	local drive = if heave < 1 then math.sin(heave * math.pi) else 0
	local strain = if s.phase == "Aim" then 1 else 0.4
	local tremble = math.sin(t * 45) * 0.018 * strain
	local pose = rest(actor)
	pose.dip = lerp(0.32, 0.1, lift) + 0.18 * drive * (1 - heave) - 0.06 * drive * heave
	pose.waist = CFrame.Angles(lerp(-0.35, 0.2, lift) + tremble + breath * 0.5, 0, tremble)
	pose.left = hand(actor, -0.4, y + tremble, z)
	pose.right = hand(actor, 0.4, y - tremble, z)
	pose.neck = CFrame.Angles(lerp(0, 0.4, lift), 0, 0)
	pose.elbowsOut = 0.6
	return pose
end

-- Écrit une pose dans le squelette ; weight < 1 : mélangée à l'animation de Roblox (haut du corps seulement)
local function apply(actor: Actor, pose: Pose, weight: number, full: boolean)
	local rig = actor.rig
	local root = rig.root.CFrame
	local under: { [string]: CFrame } = {}
	for name, joint in rig.joints do
		under[name] = joint.instance.Transform
	end
	rig:Clear()
	if full and pose.dip > 0 then
		rig:Set("Root", CFrame.new(0, -pose.dip * actor.m.hipHeight, 0))
	end
	rig:Set("Waist", pose.waist)
	rig:Set("Neck", pose.neck)
	for _, side in { "Left", "Right" } do
		local s = if side == "Left" then -1 else 1
		local p = if side == "Left" then pose.left else pose.right
		local target = bodyPoint(actor, root, p.X, p.Y, p.Z)
		local out = pose.elbowsOut
		local pole = root.RightVector * s * (0.4 + 0.6 * out) - root.UpVector * (1 - out) - root.LookVector * 0.3
		rig:Reach(side .. "Arm", target, pole)
	end
	if full then
		rig:PlantFeet(nil, nil, root.Position.Y - rig.root.Size.Y / 2 - actor.humanoid.HipHeight)
	end
	for name, joint in rig.joints do
		local mine = full or table.find(UPPER, name) ~= nil
		if mine then
			local wanted = rig.pose[name] or CFrame.identity
			joint.instance.Transform = if weight >= 1 then wanted else under[name]:Lerp(wanted, weight)
		end
	end
	local left, right = rig:PartCFrame("LeftHand"), rig:PartCFrame("RightHand")
	actor.hands = (left.Position + right.Position) / 2
end

function Fighter.Step()
	local clock = os.clock()
	for _, actor in actors do
		if not actor.character.Parent or actor.humanoid.Health <= 0 then
			release(actor)
			continue
		end
		local t = clock
		if actor.finale then
			apply(actor, finalePose(actor, actor.finale(), t), 1, true)
			continue
		end
		local dt = math.min(clock - actor.lastStep, 0.1)
		actor.lastStep = clock
		actor.holdWeight = math.clamp(actor.holdWeight + (if actor.hold then dt else -dt) / MOVES.Blend, 0, 1)
		local move = actor.move
		if move then
			local duration = MOVES.Time[move.kind] or 0.4
			local k = (clock - move.start) / duration
			if k >= 1 then
				actor.move = nil
				move = nil
			else
				local base = if actor.hold then holdPose(actor, actor.hold.kind, clock - actor.hold.start, t) else nil
				local pose = movePose(actor, move.kind, k, move.side, t)
				if base and move.kind ~= "Throw" and move.kind ~= "Beam" then
					-- Un coup pendant une pose tenue : la main libre garde la pose
					pose.left = base.left
				end
				-- Entrée et sortie du geste en douceur (le geste lui-même revient au repos)
				local weight = math.min(smooth(k / 0.12), 1)
				if not actor.hold then
					weight *= 1 - smooth((k - 0.85) / 0.15)
				end
				apply(actor, pose, weight, FULL_BODY[move.kind] == true)
			end
		end
		if not move then
			if actor.hold or actor.holdWeight > 0 then
				local held = actor.lastHold
				apply(actor, holdPose(actor, held.kind, clock - held.start, t), smooth(actor.holdWeight), false)
			else
				-- Plus rien : rend la main à Roblox
				release(actor)
			end
		end
	end
end

return Fighter
