-- Audit des animations des activités (exercices et aides), à lancer pendant une partie dans Studio, côté client
-- (MCP execute_luau, modèle Client). Studio peut être en arrière-plan : aucune image n'est nécessaire.
--
-- Pour chaque activité qui a une station (tag Station + ExerciseId) ou un habitant (tag HelperSpot + HelpId) :
-- le personnage est placé à son poste, puis on joue 3 répétitions réussies et 2 ratées, image par image (120 i/s).
-- On relève :
--   * pic : la plus grande rotation d'une articulation entre deux images (un à-coup visible dépasse ~10°) ;
--   * écart : la plus grande distance entre une paume et ce qu'elle doit saisir (rig:Grip), en studs.
-- Les objets de la carte empruntés sont des copies : rien n'est déplacé. Le personnage est remis en place.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character
local humanoid = character:FindFirstChildOfClass("Humanoid")
local Activities = player.PlayerScripts.Client.Activities
local Rig = require(Activities.Rig)

local anchors = {}
for _, station in CollectionService:GetTagged("Station") do
	local id = station:GetAttribute("ExerciseId")
	if id and not anchors[id] then
		anchors[id] = station
	end
end
for _, spot in CollectionService:GetTagged("HelperSpot") do
	local id = spot:GetAttribute("HelpId")
	if id and not anchors[id] then
		anchors[id] = if spot:IsA("BasePart") then spot else spot:FindFirstChildWhichIsA("BasePart", true)
	end
end

local root = character.HumanoidRootPart
local saved = root.CFrame
root.Anchored = true

local function angle(a: CFrame, b: CFrame): number
	local _, turn = (a:Inverse() * b):ToAxisAngle()
	return math.deg(math.abs(turn))
end

local function effort(u: number): number
	local function smooth(x: number): number
		x = math.clamp(x, 0, 1)
		return x * x * x * (x * (6 * x - 15) + 10)
	end
	if u < 0.34 then
		return smooth(u / 0.34)
	elseif u < 0.48 then
		return 1
	end
	return smooth(1 - (u - 0.48) / 0.52)
end

local report = {}
for id, anchor in anchors do
	local module = Activities:FindFirstChild(id)
	if not module then
		continue
	end
	local ok, err = pcall(function()
		local Activity = require(module)
		local rig = Rig.new(character)
		local top = anchor.CFrame * CFrame.new(0, anchor.Size.Y / 2, 0)
		root.CFrame = Activity.Stand(top) * CFrame.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
		local worstMiss = 0
		local grip = rig.Grip
		rig.Grip = function(self, limb, target, pole)
			grip(self, limb, target, pole)
			local hand = if limb == "LeftArm" then "LeftHand" else "RightHand"
			worstMiss = math.max(worstMiss, (self:PartCFrame(hand).Position - target).Magnitude)
		end
		local copies = {}
		local activity = Activity.new({
			rig = rig,
			measures = rig:Measure(humanoid),
			character = character,
			anchor = anchor,
			top = top,
			borrow = function(name)
				local folder = workspace:FindFirstChild("MapProps")
				local best, distance = nil, 12
				for _, part in if folder then folder:GetChildren() else {} do
					if part.Name == name and part:IsA("BasePart") then
						local d = (part.Position - anchor.Position).Magnitude
						if d < distance then
							best, distance = part, d
						end
					end
				end
				if best then
					local copy = best:Clone()
					table.insert(copies, copy)
					return copy
				end
				return nil
			end,
			isLocal = false,
			player = player,
		})
		local previous = nil
		local peaks = {}
		local t, successes = 0, 0
		local steps = 120 -- une répétition d'une seconde
		for rep, miss in { false, false, true, false, true } do
			local quality = if miss then { amplitude = 0.45, shake = 1 } else { amplitude = 1, shake = 0 }
			if not miss then
				successes += 1
			end
			-- un temps de repos entre deux répétitions (u = 0)
			for i = 0, steps + 30 do
				t += 1 / 120
				local u = math.min(i / steps, 1)
				local active = i > 0 and i < steps
				rig:Clear()
				activity:Pose(
					if active then effort(u) * quality.amplitude else 0,
					if active then quality.shake else 0,
					if active then u else 0,
					t,
					rep,
					successes
				)
				local snapshot = {}
				for name in rig.joints do
					snapshot[name] = rig.pose[name] or CFrame.identity
				end
				if previous then
					for name, frame in snapshot do
						peaks[name] = math.max(peaks[name] or 0, angle(previous[name], frame))
					end
				end
				previous = snapshot
			end
		end
		if activity.Destroy then
			activity:Destroy()
		end
		for _, copy in copies do
			copy:Destroy()
		end
		local worst = {}
		for name, peak in peaks do
			table.insert(worst, { name, peak })
		end
		table.sort(worst, function(a, b)
			return a[2] > b[2]
		end)
		local top3 = {}
		for k = 1, math.min(3, #worst) do
			table.insert(top3, string.format("%s %.1f°", worst[k][1], worst[k][2]))
		end
		table.insert(report, string.format("%-12s écart %.2f | pics : %s", id, worstMiss, table.concat(top3, ", ")))
	end)
	if not ok then
		table.insert(report, id .. " ERREUR " .. tostring(err))
	end
end
root.CFrame = saved
root.Anchored = false
for _, joint in character:GetDescendants() do
	if joint:IsA("Motor6D") then
		joint.Transform = CFrame.identity
	end
end
table.sort(report)
return table.concat(report, "\n")
