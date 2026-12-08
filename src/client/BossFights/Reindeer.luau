-- Rudolph, le renne bodybuildé (D140) : duel de force. Le joueur attrape Rudolph par les bois, à deux mains ; Rudolph baisse
-- la tête et pousse. Le duel avance vers celui qui perd (les deux glissent sur la glace). À chaque prise réussie, le
-- joueur fait plier la tête de Rudolph sur le côté et la glace vole sous ses sabots ; quand Rudolph réussit, il repousse le
-- joueur, qui recule en patinant. Dernière manche : son nez rouge s'allume et pulse. Fin : le joueur fait basculer
-- Rudolph sur le côté (victoire), ou Rudolph relève la tête et repousse le joueur à genoux (défaite).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fights = require(ReplicatedStorage.Shared.Config.BossFights)
local Fx = require(script.Parent.Fx)
local Poses = require(script.Parent.Poses)
local Scene = require(script.Parent.Scene)

local SETTINGS = Fights.Reindeer
local ICE = Color3.fromRGB(205, 235, 255)
local NOSE = Color3.fromRGB(255, 40, 40)

local def = {
	Distance = SETTINGS.Distance,
	BossShift = SETTINGS.BossShift,
}

function def.Setup(scene)
	local nose = scene.props:Part(Vector3.one * SETTINGS.NoseSize, NOSE, Enum.Material.Neon, "Ball")
	nose.CastShadow = false
	nose.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = NOSE
	light.Range = 12
	light.Brightness = 0
	light.Parent = nose
	scene.data.nose = nose
	scene.data.noseLight = light
	scene.data.twist = 0
end

-- Le joueur : penché en avant, jambes en fente, deux mains sur les bois ; il recule quand Rudolph pousse
function def.PlayerPose(scene, rig, m, p, shake, now)
	local data = scene.data
	local win = if scene.playerQuality ~= "Miss" then p else 0
	local shoved = math.max(scene:Recoil(scene:SinceBossImpact(now)), 0)
		* (if scene.bossQuality == "Miss" then 0 else 1)
	-- Le duel avance vers celui qui perd : le joueur recule quand Rudolph mène
	local ground = -scene.lead * SETTINGS.Push * 0.5
	Poses.Pelvis(
		rig,
		Vector3.new(0, -m.legLength * 0.12, ground + shoved * 0.5 - win * 0.3),
		0.35 + 0.1 * win - 0.15 * shoved,
		0.25 * win
	)
	Poses.Lunge(rig, m, 1, ground)
	local stand = rig.root.CFrame
	local jitter = if shake > 0 then stand.RightVector * math.sin(now * 45) * 0.06 * shake else Vector3.zero
	for _, side in { "Left", "Right" } do
		local grip = if side == "Left" then data.gripLeft else data.gripRight
		local sx = if side == "Left" then -1 else 1
		if not grip then
			local shoulder = rig:JointFrame(side .. "Shoulder").Position
			grip = shoulder + stand.LookVector * m.armLength * 0.9 + stand.UpVector * m.armLength * 0.4
		end
		rig:Grip(side .. "Arm", grip + jitter, -stand.LookVector + stand.RightVector * sx * 0.3)
	end
	-- Il serre les dents : la tête rentre dans les épaules, puis se relève quand il gagne la prise
	rig:Set("Neck", CFrame.Angles(0.15 - 0.25 * win + 0.2 * shoved, 0, 0.1 * math.sin(now * 13) * shake))
end

function def.Boss(scene, dt, now)
	local data = scene.data
	local part = scene.bossPart
	if not part then
		return
	end
	local push = scene:Strike(now - scene.bossHitAt) * (if scene.bossQuality == "Miss" then 0.3 else 1)
	local bent = scene:Recoil(now - scene.playerHitAt) * (if scene.playerQuality == "Miss" then 0 else 1)
	-- La tête plie un peu plus à chaque prise réussie, et revient doucement
	data.twist += (math.max(scene.lead, 0) * 0.6 - data.twist) * math.min(dt * 2, 1)
	local twist = math.rad(SETTINGS.Twist) * (data.twist + bent * 0.6)
	-- Le duel avance vers celui qui perd ; Rudolph charge quand il pousse
	local slide = scene.lead * SETTINGS.Push * 0.5
	scene:MoveBoss(CFrame.new(0, 0, slide + bent * 0.35 - push * 0.4) * CFrame.Angles(0.25 * push, 0, twist * 0.4))
	local toward = scene.toPlayer
	local up = Vector3.yAxis
	local rig = scene.bossRig
	local head
	if rig then
		-- Tête baissée, bois en avant ; elle plie sur le côté quand le joueur gagne la prise
		rig:Turn("UpperTorso", CFrame.Angles(0.35 + 0.2 * push, 0, twist * 0.5))
		rig:Turn("Head", CFrame.Angles(0.3, 0, twist))
		local shoulder = (rig:Joint("LeftUpperArm") + rig:Joint("RightUpperArm")) / 2
		-- Ses mains agrippent les épaules du joueur
		for _, name in { "Left", "Right" } do
			local sx = if name == "Right" then 1 else -1
			rig:Reach(name, shoulder + toward * (1.4 + 0.4 * push) + rig:Side() * sx * 0.9 - up * 0.3, -toward)
		end
		head = rig:Joint("Head")
	else
		head = part.Position + up * part.Size.Y * 0.35
	end
	-- Prises sur les bois (au-dessus de la tête, écartées), tournées avec la tête
	local side = toward:Cross(up).Unit
	local tilt = CFrame.fromAxisAngle(toward, -twist)
	local antler = head + toward * 0.3 + up * SETTINGS.AntlerUp
	data.gripLeft = head + tilt * ((antler - head) - side * SETTINGS.AntlerSide)
	data.gripRight = head + tilt * ((antler - head) + side * SETTINGS.AntlerSide)
	data.feet = Vector3.new(part.Position.X, scene.ground + 0.3, part.Position.Z)
	-- Dernière manche : le nez rouge s'allume et pulse
	local glow = if scene:Special() then 0.5 + 0.5 * math.sin(now * math.pi * 2 / SETTINGS.NosePulse) else 0
	data.nose.CFrame = CFrame.new(head + toward * 0.85 - up * 0.1)
	data.nose.Transparency = if scene:Special() then 0.15 * (1 - glow) else 1
	data.noseLight.Brightness = glow * 4
end

function def.PlayerRep(scene, quality)
	local data = scene.data
	if quality ~= "Miss" and data.feet then
		-- La glace vole sous ses sabots : il perd du terrain
		Fx.Burst(scene, data.feet, "Dust", SETTINGS.Dust * (if quality == "Perfect" then 2 else 1), ICE)
		if quality == "Perfect" then
			Fx.Burst(scene, data.gripRight or data.feet, "Sparks", 10, Color3.fromRGB(255, 225, 120))
		end
	end
end

function def.BossRep(scene, quality)
	if quality ~= "Miss" then
		local feet = scene.playerSpot + Vector3.new(0, 0.3, 0)
		task.delay(0.25, function()
			Fx.Burst(scene, feet, "Dust", SETTINGS.Dust, ICE)
		end)
		if scene:Special() and scene.data.nose then
			Fx.Burst(scene, scene.data.nose.Position, "Sparks", 8, NOSE)
		end
	end
end

function def.Finish(scene, won, t, rig, m)
	local data = scene.data
	local fall = Poses.Ease(t / SETTINGS.FallTime)
	if won then
		-- Le joueur fait basculer Rudolph sur le côté : il tombe sur la glace dans une gerbe de neige
		scene:MoveBoss(CFrame.new(0, -fall * 1.2, fall * 1.2) * CFrame.Angles(0, 0, math.rad(85) * fall))
		if fall >= 0.98 and not data.landed then
			data.landed = true
			Fx.Burst(scene, data.feet or scene.bossSpot, "Dust", SETTINGS.Dust * 3, ICE)
			Fx.Ring(scene, Vector3.new(scene.bossSpot.X, scene.ground + 0.2, scene.bossSpot.Z), ICE, 5)
			Fx.Float(scene, scene.bossSpot + Vector3.new(0, 3, 0), "💫", 3)
		end
		if rig and m then
			Poses.Victory(rig, m, t)
		end
	else
		-- Rudolph relève la tête, le nez rouge brille, et il fait le double biceps
		scene:MoveBoss(CFrame.new(0, math.abs(math.sin(t * math.pi * 3)) * 0.4, 0))
		data.nose.Transparency = 0
		data.noseLight.Brightness = 5
		local bossRig = scene.bossRig
		if bossRig then
			for _, name in { "Left", "Right" } do
				local shoulder = bossRig:Joint(name .. "UpperArm")
				local sx = bossRig:Side() * (if name == "Right" then 1 else -1)
				bossRig:Reach(name, shoulder + sx * 1.2 + Vector3.new(0, 1.3, 0), -sx)
			end
			data.nose.CFrame = CFrame.new(bossRig:Joint("Head") + scene.toPlayer * 0.85)
		end
		if rig and m then
			Poses.Slump(rig, m, t, -1)
		end
	end
end

return Scene.Activity("Reindeer", def)
