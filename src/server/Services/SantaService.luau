-- Combat de Swole Santa à la patinoire du village de Noël (D140, design/02_MECANIQUES/SAISONS.md, Config/Santa.luau).
-- Le serveur décide de tout : il tire les attaques, les date (workspace:GetServerTimeNow) et juge si le joueur est
-- touché d'après sa position ; il pose les cloches dorées (points faibles) et sait quand le joueur en touche une ; il
-- tient les vies, les manches et la finale. Les clients dessinent tout (SantaController) à partir des messages
-- Remotes.SantaUpdate, envoyés à tous : les autres joueurs regardent le combat.
-- Trois manches d'attaques (cadeaux, boule de neige géante, charge du traîneau, sucre d'orge boomerang, tempête), puis
-- la finale « Soulever le traîneau » (mini-jeu SleighLift, un run de MinigameService). Une seule patinoire : un seul
-- combat à la fois. Victoire, défaite et récompenses : BossService.EndSeasonArena (mêmes règles que les boss de stade).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Santa = require(ReplicatedStorage.Shared.Config.Santa)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local RINK_TAG = "SeasonRink"
local FINALE = Santa.Finale

local BossService
local MinigameService

type Bell = { at: Vector3, ends: number }

type Fight = {
	player: Player,
	bossId: string,
	model: Model,
	home: CFrame,
	token: number,
	hp: number,
	bossHp: number,
	round: number,
	phase: string, -- "Intro", "Round", "Break", "Finale", "End"
	center: Vector3, -- centre de la piste, à la surface de la glace
	radius: number, -- rayon utile (bord moins FieldMargin)
	edge: number, -- vrai rayon de la piste
	nextId: number,
	invulnUntil: number,
	ended: boolean,
	bossFrom: Vector3,
	bossTo: Vector3,
	moveStart: number,
	moveEnd: number,
	dizzyUntil: number,
	bells: { [number]: Bell },
	nextBellAt: number,
	interval: number, -- finale : secondes par palier (raccourci à chaque essai raté)
	attempt: number,
	good: number,
	finaleWon: boolean,
	anchor: BasePart?,
	stakes: { cash: number, mog: number },
	dev: boolean, -- test dans Studio : ni perte ni récompense
}

local fights: { [Player]: Fight } = {}
local current: Fight? = nil -- une seule patinoire
local tokens = 0

local SantaService = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function broadcast(fight: Fight, message: { [string]: any })
	message.player = fight.player
	Remotes.SantaUpdate:FireAllClients(message)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function onIce(fight: Fight, v: Vector3): Vector3
	return Vector3.new(v.X, fight.center.Y, v.Z)
end

local function alive(fight: Fight, token: number): boolean
	return not fight.ended and fight.token == token and fights[fight.player] == fight
end

local function newId(fight: Fight): number
	fight.nextId += 1
	return fight.nextId
end

local function range(pair: { number }): number
	return pair[1] + math.random() * (pair[2] - pair[1])
end

-- Un point au hasard sur la glace, entre `inner` et `outer` studs du centre
local function randomSpot(fight: Fight, inner: number, outer: number): Vector3
	local angle = math.random() * math.pi * 2
	local r = inner + math.sqrt(math.random()) * (outer - inner)
	return fight.center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
end

-- Garde un point sur la glace : à au plus `outer` et au moins `inner` studs du centre
local function clampToRink(fight: Fight, point: Vector3, inner: number, outer: number): Vector3
	local offset = flat(point - fight.center)
	local length = offset.Magnitude
	if length < 1e-3 then
		offset, length = Vector3.new(1, 0, 0), 1
	end
	return fight.center + offset.Unit * math.clamp(length, inner, outer)
end

-- Position de Santa (au sol) à un instant donné
local function bossAt(fight: Fight, t: number): Vector3
	if t >= fight.moveEnd then
		return fight.bossTo
	elseif t <= fight.moveStart then
		return fight.bossFrom
	end
	local k = (t - fight.moveStart) / (fight.moveEnd - fight.moveStart)
	return fight.bossFrom:Lerp(fight.bossTo, k)
end

local finish
local nextRound

local function hit(fight: Fight, kind: string, damage: number)
	local t = os.clock()
	if fight.ended or t < fight.invulnUntil then
		return
	end
	fight.hp = math.max(fight.hp - damage, 0)
	fight.invulnUntil = t + Santa.HitInvuln
	broadcast(fight, { state = "Hit", kind = kind, hp = fight.hp, damage = damage })
	if fight.hp <= 0 then
		finish(fight, false)
	end
end

local function hurtBoss(fight: Fight, damage: number)
	if fight.ended or fight.phase ~= "Round" then
		return
	end
	fight.bossHp = math.max(fight.bossHp - damage, 0)
	broadcast(fight, {
		state = "BossHit",
		hp = fight.bossHp,
		maxHp = Santa.Rounds[fight.round].BossHealth,
		damage = damage,
	})
	if fight.bossHp <= 0 then
		nextRound(fight, fight.round + 1)
	end
end

-- Le joueur est-il dans la zone dangereuse ? Vérifié à chaque image de `from` à `to` (avec le retard accordé)
local function watch(fight: Fight, token: number, from: number, to: number, kind: string, damage: number, test)
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local t = now() - Santa.Latency
		if not alive(fight, token) or t > to then
			connection:Disconnect()
			return
		end
		if t < from then
			return
		end
		local root = rootOf(fight.player)
		if root and test(t, root) then
			connection:Disconnect()
			hit(fight, kind, damage)
		end
	end)
end

-- Santa se déplace (saut ou charge) ; les clients l'animent entre `start` et `arrive`
local function moveBoss(fight: Fight, token: number, to: Vector3, time: number, style: string): boolean
	local t = now()
	fight.bossFrom = bossAt(fight, t)
	fight.bossTo = onIce(fight, to)
	fight.moveStart = t
	fight.moveEnd = t + time
	broadcast(
		fight,
		{ state = "Move", from = fight.bossFrom, to = fight.bossTo, start = t, arrive = t + time, style = style }
	)
	task.wait(time)
	return alive(fight, token)
end

-- ------------------------------------------------------------------ cloches dorées (points faibles)
local function addBell(fight: Fight, at: Vector3)
	local id = newId(fight)
	local spot = onIce(fight, at)
	local ends = now() + Santa.Bell.Life
	fight.bells[id] = { at = spot, ends = ends }
	broadcast(fight, { state = "Bell", id = id, at = spot, ends = ends })
end

local function removeBell(fight: Fight, id: number, taken: boolean)
	if fight.bells[id] then
		fight.bells[id] = nil
		broadcast(fight, { state = "BellGone", id = id, taken = taken })
	end
end

local function clearBells(fight: Fight)
	for id in fight.bells do
		removeBell(fight, id, false)
	end
end

-- ------------------------------------------------------------------ attaques
-- Cadeaux qui tombent du ciel : le premier sur le joueur, les autres autour
local function gifts(fight: Fight, token: number)
	local spec = Santa.Gifts
	local root = rootOf(fight.player)
	if not root then
		return
	end
	local count = math.random(spec.Count[1], spec.Count[2])
	local start = now()
	local drops = {}
	local last = start
	for i = 1, count do
		local at = onIce(fight, root.Position)
		if i > 1 then
			local angle = math.random() * math.pi * 2
			at += Vector3.new(math.cos(angle), 0, math.sin(angle)) * spec.Spread * math.sqrt(math.random())
		end
		at = clampToRink(fight, at, 0, fight.radius)
		local impact = start + spec.Lead + (i - 1) * spec.Stagger
		table.insert(drops, { at = at, impact = impact })
		last = impact
		watch(fight, token, impact, impact + 0.05, "Gifts", spec.Damage, function(_, r: BasePart)
			return flat(r.Position - at).Magnitude < spec.Radius
		end)
	end
	broadcast(
		fight,
		{ state = "Attack", kind = "Gifts", id = newId(fight), drops = drops, radius = spec.Radius, start = start }
	)
	task.wait(math.max(last - now(), 0) + 0.3)
end

-- Une droite qui passe par le joueur, d'un bord de la piste à l'autre (sens tiré au sort)
local function laneThrough(fight: Fight, through: Vector3, angle: number): (Vector3, Vector3)
	local offset = flat(through - fight.center)
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local perp = offset - dir * offset:Dot(dir)
	local reach = math.sqrt(math.max(fight.radius ^ 2 - perp.Magnitude ^ 2, 25))
	return onIce(fight, fight.center + perp - dir * reach), onIce(fight, fight.center + perp + dir * reach)
end

-- Boule de neige géante qui traverse la piste en passant par le joueur
local function snowball(fight: Fight, token: number)
	local spec = Santa.Snowball
	local root = rootOf(fight.player)
	if not root then
		return
	end
	local a, b = laneThrough(fight, root.Position, math.random() * math.pi * 2)
	local start = now()
	local roll = start + spec.Lead
	local done = roll + (b - a).Magnitude / spec.Speed
	local unit = (b - a).Unit
	broadcast(fight, {
		state = "Attack",
		kind = "Snowball",
		id = newId(fight),
		a = a,
		b = b,
		radius = spec.Radius,
		start = start,
		impact = roll,
		speed = spec.Speed,
	})
	watch(fight, token, roll, done, "Snowball", spec.Damage, function(t, r: BasePart)
		local offset = flat(r.Position - a)
		local d = offset:Dot(unit)
		local lateral = (offset - unit * d).Magnitude
		return math.abs(d - (t - roll) * spec.Speed) < spec.Radius and lateral < spec.Radius
	end)
	task.wait(done - now() + 0.2)
end

-- Charge du traîneau : Santa fonce en ligne droite à travers le joueur, puis reste étourdi (une cloche apparaît)
local function sleigh(fight: Fight, token: number)
	local spec = Santa.Sleigh
	local root = rootOf(fight.player)
	if not root then
		return
	end
	local from = bossAt(fight, now())
	local toward = flat(root.Position - from)
	if toward.Magnitude < 1 then
		toward = flat(fight.center - from)
	end
	local _, b = laneThrough(fight, from, math.atan2(toward.Z, toward.X))
	local a = onIce(fight, from)
	local start = now()
	local go = start + spec.Lead
	local length = (b - a).Magnitude
	local done = go + length / spec.Speed
	local unit = (b - a).Unit
	broadcast(fight, {
		state = "Attack",
		kind = "Sleigh",
		id = newId(fight),
		a = a,
		b = b,
		width = spec.Width,
		start = start,
		impact = go,
		speed = spec.Speed,
	})
	watch(fight, token, go, done, "Sleigh", spec.Damage, function(t, r: BasePart)
		local offset = flat(r.Position - a)
		local d = offset:Dot(unit)
		local lateral = (offset - unit * d).Magnitude
		return math.abs(d - (t - go) * spec.Speed) < spec.Width * 0.5 and lateral < spec.Width * 0.5
	end)
	task.wait(spec.Lead)
	if not moveBoss(fight, token, b, length / spec.Speed, "Charge") then
		return
	end
	-- Il cogne la bande : étourdi, une cloche tombe de son bonnet
	fight.dizzyUntil = now() + spec.Dizzy
	broadcast(fight, { state = "Dizzy", start = now(), ends = fight.dizzyUntil })
	if Santa.Bell.DizzyBell then
		addBell(fight, clampToRink(fight, b + flat(fight.center - b).Unit * 5, Santa.BossInner, fight.radius))
	end
	task.wait(spec.Dizzy)
end

-- Sucre d'orge boomerang : il part vers le joueur, puis revient dans la main de Santa
local function cane(fight: Fight, token: number)
	local spec = Santa.Cane
	local root = rootOf(fight.player)
	if not root then
		return
	end
	local from = onIce(fight, bossAt(fight, now()))
	local toward = flat(root.Position - from)
	local dir = if toward.Magnitude > 1 then toward.Unit else flat(fight.center - from).Unit
	local tip = onIce(fight, from + dir * spec.Range)
	local start = now()
	local out = start + spec.Lead
	local back = out + spec.OutTime * 2
	broadcast(fight, {
		state = "Attack",
		kind = "Cane",
		id = newId(fight),
		from = from,
		to = tip,
		width = spec.Width,
		start = start,
		impact = out,
		outTime = spec.OutTime,
	})
	-- Le sucre d'orge va de `from` à `tip` puis revient : seule sa position du moment touche
	watch(fight, token, out, back, "Cane", spec.Damage, function(t, r: BasePart)
		local k = (t - out) / spec.OutTime
		local reach = if k <= 1 then k else 2 - k
		local at = from:Lerp(tip, math.clamp(reach, 0, 1))
		return flat(r.Position - at).Magnitude < spec.Width
	end)
	task.wait(back - now() + 0.2)
end

-- Tempête de neige : toute la piste, sauf quelques cercles de lanternes
local function blizzard(fight: Fight, token: number)
	local spec = Santa.Blizzard
	local safes = {}
	for _ = 1, spec.Safes do
		table.insert(safes, onIce(fight, randomSpot(fight, Santa.BossInner, fight.radius - spec.SafeRadius)))
	end
	local start = now()
	local impact = start + spec.Lead
	broadcast(fight, {
		state = "Attack",
		kind = "Blizzard",
		id = newId(fight),
		at = fight.center,
		radius = fight.edge,
		safes = safes,
		safeRadius = spec.SafeRadius,
		start = start,
		impact = impact,
	})
	watch(fight, token, impact, impact + 0.05, "Blizzard", spec.Damage, function(_, r: BasePart)
		for _, safe in safes do
			if flat(r.Position - safe).Magnitude < spec.SafeRadius then
				return false
			end
		end
		return true
	end)
	task.wait(impact - now() + 0.4)
end

local ATTACKS = { Gifts = gifts, Snowball = snowball, Sleigh = sleigh, Cane = cane, Blizzard = blizzard }

local function pick(weights: { [string]: number }, previous: string?): string
	local total = 0
	for name, weight in weights do
		if name ~= previous then
			total += weight
		end
	end
	local roll = math.random() * total
	local chosen = previous or "Gifts"
	for name, weight in weights do
		if name ~= previous then
			chosen = name
			roll -= weight
			if roll <= 0 then
				break
			end
		end
	end
	return chosen
end

-- Une manche : attaques tirées au sort, sauts entre deux attaques, jusqu'à ce que sa vie tombe à zéro
local function roundLoop(fight: Fight, token: number)
	local rules = Santa.Rounds[fight.round]
	local previous = nil
	while alive(fight, token) do
		local name = pick(rules.Attacks, previous)
		previous = name
		ATTACKS[name](fight, token)
		if not alive(fight, token) then
			return
		end
		if math.random() < Santa.Hop.Chance then
			local to = randomSpot(fight, Santa.BossInner + 2, fight.radius - 2)
			if not moveBoss(fight, token, to, Santa.Hop.Time, "Hop") then
				return
			end
		end
		task.wait(range(rules.Pace))
	end
end

-- ------------------------------------------------------------------ finale « Soulever le traîneau »
local startFinale

local function finaleAnchor(fight: Fight): BasePart
	if fight.anchor and fight.anchor.Parent then
		return fight.anchor
	end
	local toward = flat(fight.home.Position - fight.center)
	local dir = if toward.Magnitude > 1 then toward.Unit else Vector3.new(0, 0, -1)
	local at = fight.center + dir * FINALE.Distance
	local part = Instance.new("Part")
	part.Name = "SantaFinaleSpot"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(4, 0.2, 4)
	-- Le joueur fait face au centre de la piste
	part.CFrame = CFrame.lookAt(at + Vector3.new(0, 0.1, 0), fight.center + Vector3.new(0, 0.1, 0))
	part.Parent = workspace
	fight.anchor = part
	return part
end

function startFinale(fight: Fight)
	local token = fight.token
	if fight.ended then
		return
	end
	if MinigameService.IsBusy(fight.player) then
		-- Un autre mini-jeu encore ouvert : il s'arrête, sinon la finale ne commencerait jamais
		MinigameService.EndRun(fight.player, "Stopped")
	end
	fight.good = 0
	local anchor = finaleAnchor(fight)
	-- Le serveur pose lui-même le joueur au point de la finale (le client l'y cale ensuite)
	local root = rootOf(fight.player)
	if root then
		root.CFrame = anchor.CFrame + Vector3.new(0, 4, 0)
		root.AssemblyLinearVelocity = Vector3.zero
	end
	broadcast(fight, { state = "Finale", attempt = fight.attempt, needed = FINALE.Needed, anchor = anchor })
	local started = MinigameService.StartRun(fight.player, {
		kind = "Boss",
		id = "SleighLift",
		minigame = "SleighLift",
		interval = fight.interval,
		total = FINALE.Needed + FINALE.Spare,
		anchor = anchor,
		timingScale = FINALE.TimingScale,
		level = math.min(fight.attempt, 2),
		titleKey = "Santa.FinaleTitle",
		onRep = function(player, quality)
			if fights[player] ~= fight or fight.ended then
				return nil
			end
			if quality == "Miss" then
				-- Le traîneau retombe d'un palier, en plein sur les bras
				hit(fight, "Fall", FINALE.FallDamage)
			else
				fight.good += 1
			end
			broadcast(fight, { state = "FinaleRep", quality = quality, good = fight.good, needed = FINALE.Needed })
			if fight.good >= FINALE.Needed and not fight.finaleWon then
				fight.finaleWon = true
				task.defer(MinigameService.EndRun, player, "Completed")
			end
			return nil
		end,
		onEnd = function(player, reason)
			if fights[player] ~= fight or fight.ended or fight.token ~= token then
				return nil
			end
			if fight.finaleWon then
				finish(fight, true)
			elseif reason == "Stopped" or reason == "Left" or reason == "TooFar" then
				-- Lâcher le traîneau en plein combat : c'est abandonner
				finish(fight, false)
			else
				-- Pas assez de paliers : il retombe, on recommence un peu plus vite
				fight.attempt += 1
				fight.interval = math.max(fight.interval * FINALE.Speedup, FINALE.MinInterval)
				broadcast(fight, { state = "FinaleFall", hp = fight.hp, attempt = fight.attempt })
				task.delay(FINALE.Restart, function()
					if alive(fight, token) then
						startFinale(fight)
					end
				end)
			end
			return nil
		end,
	})
	if not started then
		finish(fight, false)
	end
end

-- ------------------------------------------------------------------ manches
function nextRound(fight: Fight, index: number)
	fight.token += 1
	local token = fight.token
	clearBells(fight)
	if index > #Santa.Rounds then
		-- Plus de vie : Santa s'effondre dans son traîneau, le joueur doit le soulever
		fight.phase = "Finale"
		fight.interval = FINALE.Interval
		fight.attempt = 0
		local anchor = finaleAnchor(fight)
		-- Santa vient se poser à côté du point de la finale
		task.spawn(function()
			if moveBoss(fight, token, anchor.Position, Santa.Hop.Time, "Hop") then
				task.wait(Santa.RoundBreak * 0.5)
				if alive(fight, token) then
					startFinale(fight)
				end
			end
		end)
		return
	end
	fight.phase = if index == 1 then "Round" else "Break"
	fight.round = index
	fight.bossHp = Santa.Rounds[index].BossHealth
	broadcast(fight, {
		state = "Round",
		round = index,
		rounds = #Santa.Rounds,
		bossHp = fight.bossHp,
		maxHp = fight.bossHp,
		pause = if index == 1 then 0 else Santa.RoundBreak,
	})
	task.delay(if index == 1 then 0 else Santa.RoundBreak, function()
		if alive(fight, token) then
			fight.phase = "Round"
			fight.nextBellAt = os.clock() + range(Santa.Bell.Every)
			roundLoop(fight, token)
		end
	end)
end

-- Contrôles réguliers : cloches touchées ou fanées, nouvelles cloches, joueur sorti de la piste
local function tick(fight: Fight)
	local root = rootOf(fight.player)
	local humanoid = fight.player.Character and fight.player.Character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		finish(fight, false)
		return
	end
	if fight.phase ~= "Round" then
		return
	end
	local t = now()
	for id, bell in fight.bells do
		if t >= bell.ends then
			removeBell(fight, id, false)
		elseif
			flat(root.Position - bell.at).Magnitude < Santa.Bell.Radius
			and math.abs(root.Position.Y - bell.at.Y) < 8
		then
			removeBell(fight, id, true)
			hurtBoss(fight, Santa.Bell.Damage)
			if fight.ended or fight.phase ~= "Round" then
				return
			end
		end
	end
	if os.clock() >= fight.nextBellAt then
		fight.nextBellAt = os.clock() + range(Santa.Bell.Every)
		addBell(fight, randomSpot(fight, Santa.BossInner, fight.radius - 2))
	end
	-- Sorti de la piste : remis sur la glace, avec une petite pénalité
	local offset = flat(root.Position - fight.center)
	if offset.Magnitude > fight.edge + Santa.LeaveMargin then
		local back = fight.center + offset.Unit * (fight.radius - 4)
		root.CFrame = CFrame.lookAt(back + Vector3.new(0, 4, 0), fight.center + Vector3.new(0, 4, 0))
		root.AssemblyLinearVelocity = Vector3.zero
		hit(fight, "Leave", Santa.LeaveDamage)
	end
end

-- ------------------------------------------------------------------ début et fin
function finish(fight: Fight, won: boolean)
	if fight.ended then
		return
	end
	fight.ended = true
	fight.phase = "End"
	fight.token += 1
	clearBells(fight)
	if MinigameService.IsBusy(fight.player) then
		MinigameService.EndRun(fight.player, "Stopped")
	end
	broadcast(fight, { state = "End", won = won, delay = Santa.EndDelay })
	local player = fight.player
	task.delay(Santa.EndDelay, function()
		fights[player] = nil
		if current == fight then
			current = nil
		end
		if fight.anchor then
			fight.anchor:Destroy()
		end
		local model = fight.model
		if model.Parent then
			model:PivotTo(fight.home)
			model:SetAttribute("Scripted", nil)
		end
		player:SetAttribute("InFight", nil)
		if player.Parent and not fight.dev then
			BossService.EndSeasonArena(player, fight.bossId, won, fight.stakes)
		end
	end)
end

-- Lance le combat : le joueur est posé sur la glace, Santa saute de son trône. Faux si la patinoire est prise.
function SantaService.Challenge(
	player: Player,
	bossId: string,
	model: Model?,
	stakes: { cash: number, mog: number }
): boolean
	if current or fights[player] or not model or not model.PrimaryPart then
		return false
	end
	local rink = nil
	for _, part in CollectionService:GetTagged(RINK_TAG) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			rink = part
			break
		end
	end
	local root = rootOf(player)
	if not rink or not root then
		return false
	end
	-- La glace est un cylindre couché (axe X) : rayon = Size.Y / 2, dessus = centre + Size.X / 2
	local edge = rink.Size.Y / 2
	local center = Vector3.new(rink.Position.X, rink.Position.Y + rink.Size.X / 2, rink.Position.Z)
	tokens += 1
	local home = model:GetPivot()
	local fight: Fight = {
		player = player,
		bossId = bossId,
		model = model,
		home = home,
		token = tokens * 1000,
		hp = Santa.Health,
		bossHp = Santa.Rounds[1].BossHealth,
		round = 0,
		phase = "Intro",
		center = center,
		radius = edge - Santa.FieldMargin,
		edge = edge,
		nextId = 0,
		invulnUntil = 0,
		ended = false,
		bossFrom = center,
		bossTo = center,
		moveStart = 0,
		moveEnd = 0,
		dizzyUntil = 0,
		bells = {},
		nextBellAt = math.huge,
		interval = FINALE.Interval,
		attempt = 0,
		good = 0,
		finaleWon = false,
		anchor = nil,
		stakes = stakes,
		dev = false,
	}
	fights[player] = fight
	current = fight
	-- Point de la finale créé dès le début : il est arrivé chez tous les clients quand la finale commence
	finaleAnchor(fight)
	player:SetAttribute("InFight", true)
	model:SetAttribute("Scripted", true)

	-- Le joueur sur la glace, côté trône, face au centre ; Santa en face
	local toward = flat(home.Position - center)
	local dir = if toward.Magnitude > 1 then toward.Unit else Vector3.new(0, 0, -1)
	local stand = center + dir * Santa.StartDistance
	root.CFrame = CFrame.lookAt(stand + Vector3.new(0, 4, 0), center + Vector3.new(0, 4, 0))
	root.AssemblyLinearVelocity = Vector3.zero
	local bossStart = onIce(fight, center - dir * Santa.StartDistance)
	-- Valeur côté serveur (les clients l'animent eux-mêmes) : elle change à la fin, quand il retourne au trône
	local body = model.PrimaryPart :: BasePart
	local pivotFromBody = body.CFrame:ToObjectSpace(home)
	local bodyAt = bossStart + Vector3.new(0, body.Size.Y / 2, 0)
	model:PivotTo(CFrame.lookAt(bodyAt, Vector3.new(stand.X, bodyAt.Y, stand.Z)) * pivotFromBody)
	fight.bossFrom = onIce(fight, home.Position)
	fight.bossTo = bossStart
	fight.moveStart = now()
	fight.moveEnd = now() + Santa.IntroTime * 0.6

	broadcast(fight, {
		state = "Start",
		boss = model,
		bossId = bossId,
		center = center,
		edge = edge,
		hp = fight.hp,
		maxHp = Santa.Health,
		from = home.Position,
		to = bossStart,
		start = fight.moveStart,
		arrive = fight.moveEnd,
		intro = Santa.IntroTime,
		rounds = #Santa.Rounds,
	})
	local token = fight.token
	task.delay(Santa.IntroTime, function()
		if alive(fight, token) then
			nextRound(fight, 1)
		end
	end)
	task.spawn(function()
		while fights[player] == fight and not fight.ended do
			tick(fight)
			task.wait(Santa.Tick)
		end
	end)
	return true
end

-- Tests dans Studio (DevService « Santa ») : combat sans enjeu, saut de manche, fin immédiate
function SantaService.Dev(player: Player, action: string, value: number?): any
	if not RunService:IsStudio() then
		return false
	end
	local fight = fights[player]
	if action == "Start" then
		local model = nil
		for _, d in workspace:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("BossId") == "Santa" then
				model = d
				break
			end
		end
		local ok = SantaService.Challenge(player, "Santa", model, { cash = 0, mog = 0 })
		if ok then
			fights[player].dev = true
		end
		return ok
	elseif not fight then
		return false
	elseif action == "Round" then
		nextRound(fight, value or 2)
		return true
	elseif action == "Win" or action == "Lose" then
		finish(fight, action == "Win")
		return true
	elseif action == "State" then
		local bells = {}
		for _, bell in fight.bells do
			table.insert(bells, bell.at)
		end
		return {
			hp = fight.hp,
			bossHp = fight.bossHp,
			round = fight.round,
			phase = fight.phase,
			good = fight.good,
			bells = bells,
		}
	elseif action == "Heal" then
		fight.hp = Santa.Health
		return true
	end
	return false
end

function SantaService.IsFighting(player: Player): boolean
	return fights[player] ~= nil
end

function SantaService.IsBusy(): boolean
	return current ~= nil
end

-- Un joueur qui arrive pendant un combat voit où il en est
local function syncTo(player: Player)
	local fight = current
	if not fight or fight.ended then
		return
	end
	Remotes.SantaUpdate:FireClient(player, {
		state = "Start",
		player = fight.player,
		boss = fight.model,
		bossId = fight.bossId,
		center = fight.center,
		edge = fight.edge,
		hp = fight.hp,
		maxHp = Santa.Health,
		from = fight.bossTo,
		to = fight.bossTo,
		start = 0,
		arrive = 0,
		intro = 0,
		rounds = #Santa.Rounds,
		join = true,
	})
end

function SantaService.Init(services)
	BossService = services.BossService
	MinigameService = services.MinigameService
end

function SantaService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.delay(5, syncTo, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local fight = fights[player]
		if fight then
			finish(fight, false)
		end
	end)
end

return SantaService
