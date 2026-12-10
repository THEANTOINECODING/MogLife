-- Statue de la Gym Family, au centre de la ville (D149, world/Map/Town/GroupStatue) : sur un socle de marbre violet et
-- d'or, le GOD MOGGER porte la tenue offerte aux membres du groupe Roblox et tourne lentement. Un panneau dit quoi
-- faire ; l'invite (touche E) ouvre la fenêtre Roblox « rejoindre le groupe » si besoin, puis demande la récompense.
-- Le serveur vérifie l'appartenance au groupe (RewardsService) : le client ne fait que demander.

local CollectionService = game:GetService("CollectionService")
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Look = require(ReplicatedStorage.Shared.Look)
local Outfit = require(ReplicatedStorage.Shared.Outfit)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Rewards = require(ReplicatedStorage.Shared.Config.Rewards)
local StyleSets = require(ReplicatedStorage.Shared.Config.StyleSets)
local Texts = require(ReplicatedStorage.Shared.Config.Texts)
local Ui = require(script.Parent.Parent.Ui)

local TAG = "GroupStatue"
local GROUP = Rewards.Group
local SETTINGS = GROUP.Statue
local GOLD = Color3.fromRGB(255, 205, 70)

local player = Players.LocalPlayer

local GroupStatueController = {}

type Statue = { anchor: BasePart, model: Model?, prompt: ProximityPrompt?, sign: BillboardGui, status: TextLabel }

local statues: { Statue } = {}
local claimed = false
local asking = false

local function outfitName(): string
	return Texts.Get(`StyleSet.{GROUP.StyleSet}`)
end

local function refresh()
	for _, statue in statues do
		if statue.prompt then
			statue.prompt.Enabled = GROUP.GroupId ~= 0 and not claimed
		end
		statue.status.Text = if claimed then Texts.Get("Group.StatueClaimed") else Texts.Get("Group.StatueHow")
	end
end

-- Rejoindre si besoin (fenêtre Roblox), puis demander la récompense : le serveur vérifie
local function claim()
	if asking or GROUP.GroupId == 0 then
		return
	end
	asking = true
	task.spawn(function()
		local ok, member = pcall(function()
			return player:IsInGroupAsync(GROUP.GroupId)
		end)
		if not (ok and member) then
			pcall(function()
				GroupService:PromptJoinAsync(GROUP.GroupId)
			end)
		end
		Remotes.RewardsAction:FireServer("ClaimGroup")
		asking = false
	end)
end

local function build(anchor: Instance)
	if not anchor:IsA("BasePart") then
		return
	end
	local set = StyleSets.ById[GROUP.StyleSet]
	local base = anchor.CFrame * CFrame.new(0, -anchor.Size.Y / 2, 0)
	local model: Model? = nil
	if set then
		local look = Look.Default()
		look.Expression = "Determined"
		model = Outfit.Build("GodMogger", { set.top, set.bottom }, { look = look })
	end
	if model then
		model.Name = "GroupStatueOutfit"
		model:ScaleTo(SETTINGS.Scale)
		model:PivotTo(base)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
		model.Parent = workspace
	end
	-- Panneau : titre, tenue offerte, consigne
	local sign = Instance.new("BillboardGui")
	sign.Name = "GroupStatueSign"
	sign.Size = UDim2.fromScale(SETTINGS.SignSize[1], SETTINGS.SignSize[2])
	sign.StudsOffsetWorldSpace = Vector3.new(0, SETTINGS.SignHeight, 0)
	sign.MaxDistance = SETTINGS.SignDistance
	sign.LightInfluence = 0
	sign.Adornee = anchor
	sign.Parent = anchor
	local panel = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Dark,
		BackgroundTransparency = 0.15,
		Parent = sign,
	}, { Ui.corner(UDim.new(0, 14)), Ui.stroke(GOLD, 3) })
	Ui.label({
		Position = UDim2.fromScale(0.05, 0.04),
		Size = UDim2.fromScale(0.9, 0.32),
		Text = Texts.Get("Group.StatueTitle"),
		TextColor3 = GOLD,
		Parent = panel,
	})
	Ui.label({
		Position = UDim2.fromScale(0.05, 0.38),
		Size = UDim2.fromScale(0.9, 0.28),
		Text = Texts.Get("Group.StatueReward", { outfit = outfitName() }),
		TextColor3 = Color3.new(1, 1, 1),
		Parent = panel,
	})
	local status = Ui.label({
		Position = UDim2.fromScale(0.05, 0.68),
		Size = UDim2.fromScale(0.9, 0.26),
		Text = Texts.Get("Group.StatueHow"),
		TextColor3 = Color3.fromRGB(200, 190, 230),
		Parent = panel,
	})
	-- Invite (E au clavier : F sert ailleurs)
	local prompt: ProximityPrompt? = nil
	if GROUP.GroupId ~= 0 then
		local p = Instance.new("ProximityPrompt")
		p.ActionText = Texts.Get("Group.StatueAction")
		p.ObjectText = outfitName()
		p.KeyboardKeyCode = Enum.KeyCode.E
		p.HoldDuration = 0
		p.RequiresLineOfSight = false
		p.MaxActivationDistance = SETTINGS.PromptDistance
		p.Parent = anchor
		p.Triggered:Connect(claim)
		prompt = p
	end
	-- Lumière dorée sur la statue
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 16
	light.Brightness = 1.5
	light.Parent = anchor
	table.insert(statues, { anchor = anchor, model = model, prompt = prompt, sign = sign, status = status })
	refresh()
end

function GroupStatueController.Start()
	Remotes.RewardsState.OnClientEvent:Connect(function(state)
		if typeof(state) == "table" and state.groupClaimed ~= nil then
			claimed = state.groupClaimed == true
			refresh()
		end
	end)
	-- Les modèles du jeu arrivent après le joueur : on attend qu'ils soient là pour habiller la statue
	task.spawn(function()
		local bodies = ReplicatedStorage:WaitForChild("Bodies", 60)
		local style = ReplicatedStorage:WaitForChild("Style", 60)
		if not bodies or not style then
			return
		end
		for _, anchor in CollectionService:GetTagged(TAG) do
			build(anchor)
		end
		CollectionService:GetInstanceAddedSignal(TAG):Connect(build)
	end)
	RunService.Heartbeat:Connect(function()
		local angle = os.clock() * SETTINGS.Spin
		for _, statue in statues do
			if statue.model and statue.model.Parent then
				local base = statue.anchor.CFrame * CFrame.new(0, -statue.anchor.Size.Y / 2, 0)
				statue.model:PivotTo(base * CFrame.Angles(0, angle, 0))
			end
		end
	end)
end

return GroupStatueController
