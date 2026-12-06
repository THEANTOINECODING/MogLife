-- Jingles, le chef des lutins (D140) : bataille de boules de neige. Chacun une boule dans la main, face à face. À
-- chaque coup réussi, le joueur arme et lance : la boule vole en cloche et éclate sur la tête de Jingles (il secoue la
-- tête, de la neige plein la figure). Quand Jingles réussit, c'est le joueur qui la prend. Raté : la boule tombe court
-- dans la neige. Dernière manche : Jingles lance des salves de trois boules. Fin : une boule de neige géante roule et
-- ensevelit le perdant ; le vainqueur exulte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fights = require(ReplicatedStorage.Shared.Config.BossFights)
local Fx = require(script.Parent.Fx)
local Poses = require(script.Parent.Poses)
local Scene = require(script.Parent.Scene)

local SETTINGS = Fights.ElfChief
local SNOW = Color3.fromRGB(240, 248, 255)
local SNOW_SHADE = Color3.fromRGB(200, 222, 245)

type Shot = { part: BasePart, from: Vector3, to: Vector3, start: number, landed: boolean, onLand: (Vector3) -> () }

local def = {
	Distance = SETTINGS.Distance,
	BossShift = SETTINGS.BossShift,
}

local function ball(scene, diameter: number): BasePart
	local part = scene.props:Part(Vector3.one * diameter, SNOW, Enum.Material.Snow, "Ball")
	part.CastShadow = false
	return part
end

-- Une boule qui vole en cloche de `from` à `to` ; onLand est appelé à l'arrivée
local function throw(scene, from: Vector3, to: Vector3, delay: number, onLand: (Vector3) -> ())
	table.insert(
		scene.data.shots,
		{
			part = ball(scene, SETTINGS.Ball),
			from = from,
			to = to,
			start = os.clock() + delay,
			landed = false,
			onLand = onLand,
		} :: Shot
	)
end

local function splash(scene, at: Vector3, count: number)
	Fx.Burst(scene, at, "Feathers", count, SNOW)
	Fx.Burst(scene, at, "Dust", math.max(count // 3, 3), SNOW_SHADE)
end

local function updateShots(scene, now: number)
	local shots: { Shot } = scene.data.shots
	for i = #shots, 1, -1 do
		local shot = shots[i]
		local t = (now - shot.start) / SETTINGS.FlightTime
		if t < 0 then
			shot.part.Transparency = 1
		elseif t < 1 then
			shot.part.Transparency = 0
			local p = shot.from:Lerp(shot.to, t) + Vector3.new(0, SETTINGS.Arc * 4 * t * (1 - t), 0)
			shot.part.CFrame = CFrame.new(p) * CFrame.Angles(t * 9, t * 5, 0)
		else
			shot.part:Destroy()
			table.remove(shots, i)
			shot.onLand(shot.to)
		end
	end
end

function def.Setup(scene)
	scene.data.shots = {}
	scene.data.playerBall = ball(scene, SETTINGS.Ball)
	scene.data.bossBall = ball(scene, SETTINGS.Ball * 1.1)
	scene.data.playerSnowAt = -math.huge
	scene.data.bossSnowAt = -math.huge
end

-- Le joueur : boule armée derrière l'épaule, il la lance à chaque coup réussi ; il encaisse les boules de Jingles
function def.PlayerPose(scene, rig, m, p, shake, now)
	local throwing = if scene.playerQuality ~= "Miss" then p else p * 0.6
	local taken = scene:Pulse(now - scene.data.playerSnowAt, 0.55)
	Poses.Pelvis(
		rig,
		Vector3.new(0, -m.legLength * 0.07, taken * 0.35),
		0.18 * throwing - 0.25 * taken,
		0.45 * throwing
	)
	Poses.Lunge(rig, m, 0.75)
	local stand = rig.root.CFrame
	local shoulder = rig:JointFrame("RightShoulder").Position
	local cocked = shoulder + stand.UpVector * m.armLength * 0.55 - stand.LookVector * m.armLength * 0.55
	local release = shoulder + stand.LookVector * m.armLength * 0.95 + stand.UpVector * m.armLength * 0.25
	local jitter = if shake > 0 then stand.RightVector * math.sin(now * 40) * 0.08 * shake else Vector3.zero
	rig:Reach("RightArm", cocked:Lerp(release, throwing) + jitter, stand.RightVector - stand.LookVector * 0.3)
	-- Bras gauche tendu vers la cible pour viser ; il protège son visage quand une boule arrive
	local left = rig:JointFrame("LeftShoulder").Position
	local aim = left + stand.LookVector * m.armLength * 0.85 + stand.UpVector * m.armLength * 0.2
	local guard = rig:PartCFrame("Head").Position + stand.LookVector * 0.7
	rig:Reach("LeftArm", aim:Lerp(guard, taken), -stand.UpVector)
	rig:Set("Neck", CFrame.Angles(-0.1 + 0.3 * taken, 0.5 * taken * math.sin(now * 30), 0))
	-- La boule est dans la main tant qu'elle n'est pas partie (cachée juste après le lancer)
	local data = scene.data
	data.playerHand = rig:Palm("Right")
	data.playerHead = rig:PartCFrame("Head").Position
	data.playerBall.Transparency = if throwing > 0.85 then 1 else 0
	data.playerBall.CFrame = CFrame.new(data.playerHand)
end

function def.Boss(scene, _dt, now)
	local data = scene.data
	updateShots(scene, now)
	local part = scene.bossPart
	if not part then
		return
	end
	local swing = scene:Strike(now - scene.bossHitAt) * (if scene.bossQuality == "Miss" then 0.6 else 1)
	local hit = scene:Pulse(now - data.bossSnowAt, 0.6)
	-- Il esquive à moitié et recule quand il prend une boule ; il sautille quand il mène
	local hop = if scene.lead < -0.3 then math.abs(math.sin(now * 7)) * 0.35 else 0
	scene:MoveBoss(CFrame.new(0, hop, hit * 0.5) * CFrame.Angles(-0.25 * hit, 0, 0.18 * hit * math.sin(now * 25)))
	local rig = scene.bossRig
	local toward = scene.toPlayer
	local up = Vector3.yAxis
	if not rig then
		data.bossHand = part.Position + toward * 1.2 + up * 0.8
		data.bossHead = part.Position + up * part.Size.Y * 0.35
		data.bossBall.CFrame = CFrame.new(data.bossHand)
		return
	end
	rig:Turn("UpperTorso", CFrame.Angles(0.15 * swing - 0.2 * hit, 0.45 * swing, 0))
	rig:Turn("Head", CFrame.Angles(-0.3 * hit, 0.6 * hit * math.sin(now * 28), 0))
	local shoulder = rig:Joint("RightUpperArm")
	local cocked = shoulder + up * 1.3 - toward * 1.1
	local release = shoulder + toward * 2 + up * 0.6
	rig:Reach("Right", cocked:Lerp(release, math.max(swing, 0)), up)
	-- Main gauche : une nouvelle boule toujours prête (il est chef, il a du stock)
	rig:Reach("Left", rig:Joint("LeftUpperArm") + toward * 0.9 - up * 0.4, -up)
	data.bossHand = rig:Palm("Right")
	data.bossHead = rig:Joint("Head") + up * 0.5
	data.bossBall.Transparency = if swing > 0.85 then 1 else 0
	data.bossBall.CFrame = CFrame.new(data.bossHand)
end

function def.PlayerRep(scene, quality)
	local data = scene.data
	if not data.playerHand then
		return
	end
	task.delay(0.12, function()
		if quality == "Miss" then
			-- Raté : la boule tombe court, dans la neige entre les deux
			throw(scene, data.playerHand, scene.middle + Vector3.new(0, 0.2, 0), 0, function(at)
				splash(scene, at, SETTINGS.Splash // 2)
			end)
		elseif data.bossHead then
			throw(scene, data.playerHand, data.bossHead, 0, function(at)
				data.bossSnowAt = os.clock()
				splash(scene, at, if quality == "Perfect" then SETTINGS.Splash * 2 else SETTINGS.Splash)
				if quality == "Perfect" then
					Fx.Ring(scene, at, SNOW, 4)
					Fx.Float(scene, at + Vector3.new(0, 1, 0), "❄️", 3)
				end
			end)
		end
	end)
end

function def.BossRep(scene, quality)
	local data = scene.data
	if quality == "Miss" or not data.bossHand or not data.playerHead then
		return
	end
	-- Lancer au moment où son bras part ; dernière manche : une salve
	local count = if scene:Special() then SETTINGS.Volley else 1
	task.delay(0.28, function()
		if not data.bossHand or not data.playerHead then
			return
		end
		for n = 1, count do
			local offset = (n - (count + 1) / 2) * SETTINGS.VolleySpread
			local side = scene.toPlayer:Cross(Vector3.yAxis)
			local target = data.playerHead + side * offset
			throw(scene, data.bossHand, target, (n - 1) * SETTINGS.VolleyGap, function(at)
				data.playerSnowAt = os.clock()
				splash(scene, at, SETTINGS.Splash)
			end)
		end
	end)
end

function def.Finish(scene, won, t, rig, m)
	local data = scene.data
	local roll = Poses.Ease(t * 1.8)
	local size = SETTINGS.GiantBall
	if not data.giant then
		data.giant = ball(scene, 1)
		data.giant.Color = SNOW
	end
	-- La boule géante arrive du côté en roulant et grossit jusqu'à recouvrir le perdant
	local loser = if won then scene.bossSpot else scene.playerSpot
	local side = scene.toPlayer:Cross(Vector3.yAxis)
	local stop = Vector3.new(loser.X, scene.ground + size * 0.42, loser.Z)
	local from = stop + side * 14
	local d = math.max(size * roll, 0.5)
	data.giant.Size = Vector3.one * d
	data.giant.CFrame = CFrame.new(from:Lerp(stop, roll)) * CFrame.Angles(0, 0, -roll * 6)
	if roll >= 0.98 and not data.buried then
		data.buried = true
		splash(scene, stop + Vector3.new(0, size * 0.4, 0), SETTINGS.Splash * 3)
		Fx.Ring(scene, Vector3.new(stop.X, scene.ground + 0.2, stop.Z), SNOW, size)
	end
	if won then
		-- Jingles s'enfonce sous la neige
		scene:MoveBoss(CFrame.new(0, -roll * 1.2, 0) * CFrame.Angles(-0.3 * roll, 0, 0))
		if rig and m then
			Poses.Victory(rig, m, t)
		end
	else
		local hop = math.abs(math.sin(t * math.pi * 5)) * 0.7
		scene:MoveBoss(CFrame.new(0, hop, 0))
		local bossRig = scene.bossRig
		if bossRig then
			for _, name in { "Left", "Right" } do
				local sx = if name == "Right" then 1 else -1
				bossRig:Reach(
					name,
					bossRig:Joint(name .. "UpperArm") + bossRig:Side() * sx * 1 + Vector3.new(0, 1.6, 0),
					Vector3.yAxis
				)
			end
		end
		if rig and m then
			Poses.Slump(rig, m, t, 0)
		end
	end
end

return Scene.Activity("ElfChief", def)
