-- Finale du combat de Swole Santa (D140) : le joueur soulève à bout de bras le traîneau où Santa, à bout de souffle,
-- fait encore le double biceps. Plus il réussit de paliers (mini-jeu SleighLift), plus le traîneau monte ; un raté le
-- fait plonger. Le traîneau est local ; le modèle de Santa est tenu ici pendant le run (SantaController le laisse),
-- puis rendu là où il était.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Santa = require(ReplicatedStorage.Shared.Config.Santa)
local BossRig = require(script.Parent.BossRig)
local SantaProps = require(script.Parent.Parent.SantaProps)
local SantaController = require(script.Parent.Parent.Controllers.SantaController)

local SLEIGH_SCALE = 1.5
local NEEDED = Santa.Finale.Needed

local SleighLift = {}
SleighLift.__index = SleighLift

function SleighLift.Stand(top: CFrame): CFrame
	return top
end

function SleighLift.new(ctx)
	local self = setmetatable({ ctx = ctx, lift = 0, dip = 0 }, SleighLift)
	self.sleigh = SantaProps.Sleigh(SLEIGH_SCALE)
	local model = SantaController.Current()
	if model and model.PrimaryPart then
		local body = model.PrimaryPart :: BasePart
		self.santa = model
		self.body = body
		self.saved = model:GetPivot()
		self.pivotFromBody = body.CFrame:ToObjectSpace(self.saved)
		self.bossRig = BossRig.new(model)
	end
	return self
end

function SleighLift:Pose(p: number, shake: number, _u: number, time: number, _count: number, successes: number)
	local ctx = self.ctx
	local rig, m = ctx.rig, ctx.measures
	local root = rig.root.CFrame
	-- Hauteur visée : un cran par palier réussi ; un raté (tremblement fort) le fait plonger un instant
	local goal = math.clamp((successes or 0) / NEEDED, 0, 1)
	self.lift += (goal - self.lift) * 0.08
	self.dip = math.max(self.dip * 0.92, if shake > 0.6 then 1 else 0)
	local lift = math.max(self.lift - self.dip * 0.25, 0)
	local tremble = math.sin(time * 34) * 0.08 * (0.4 + shake)

	-- Il plie un peu les genoux et se cambre sous le poids
	rig:Set("Waist", CFrame.Angles(-0.12 * (1 - lift) + tremble * 0.3, 0, 0))
	local shoulderY = root:PointToObjectSpace(rig:JointFrame("RightShoulder").Position).Y
	local height = shoulderY + m.armLength * (0.25 + 0.75 * lift) + p * 0.25 + tremble
	for _, side in { -1, 1 } do
		local target = root * Vector3.new(side * 1.6, height, -0.4)
		rig:Grip(if side < 0 then "LeftArm" else "RightArm", target, root.RightVector * side - root.UpVector * 0.3)
	end

	-- Le traîneau posé sur les paumes, en travers (sa longueur suit les épaules), qui tangue
	local mid = (rig:Palm("Left") + rig:Palm("Right")) / 2
	local sway = math.sin(time * 2.3) * 0.06 + tremble * 0.4
	local sleighCF = CFrame.new(mid)
		* root.Rotation
		* CFrame.Angles(0, math.pi / 2, 0)
		* CFrame.Angles(sway, 0, 0)
		* CFrame.new(0, -0.2, 0)
	self.sleigh:PivotTo(sleighCF)

	-- Santa debout dans le traîneau, face à la caméra du joueur, qui fait le double biceps
	local santa, body = self.santa, self.body
	if santa and body and santa.Parent then
		local seat = sleighCF * CFrame.new(0, SantaProps.SeatY * SLEIGH_SCALE, 0)
		local bodyCF = CFrame.new(seat.Position + seat.UpVector * body.Size.Y / 2)
			* root.Rotation
			* CFrame.Angles(0, math.pi, 0)
			* CFrame.Angles(0, 0, sway)
		santa:PivotTo(bodyCF * self.pivotFromBody)
		local bossRig = self.bossRig
		if bossRig then
			bossRig:Clear()
			local up = bodyCF.UpVector
			local right = bossRig:Side()
			local flex = 2 + math.sin(time * 4) * 0.4
			bossRig:Reach("Left", bossRig:Joint("LeftUpperArm") - right * 2.4 + up * flex, -up)
			bossRig:Reach("Right", bossRig:Joint("RightUpperArm") + right * 2.4 + up * flex, -up)
			bossRig:Apply()
		end
	end
end

function SleighLift:Destroy()
	self.sleigh:Destroy()
	if self.bossRig then
		self.bossRig:Release()
	end
	if self.santa and self.santa.Parent and self.saved then
		self.santa:PivotTo(self.saved)
	end
end

return SleighLift
