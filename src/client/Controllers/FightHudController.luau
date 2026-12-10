-- Pendant un combat (Mog-off de boss, Dieu du Pump au Colisée, Swole Santa : attribut InFight posé par le serveur),
-- les menus et fenêtres sont rangés, les invites de proximité coupées et les raccourcis des menus ignorés. Sur un
-- clavier AZERTY comme QWERTY, F (fléchir / saisir au Colisée) ouvrait aussi le sac de snacks ou une invite de duel.
-- Les écrans propres aux combats (Boss, Minigame, PumpGod, SantaFight, ColosseumFx…) ne sont pas touchés.

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local FightHudController = {}

-- Menus et fenêtres rangés pendant un combat (la colonne de gauche passe par MinigameController.SetSideButtonsHidden)
local MENU_GUIS = {
	Boosts = true,
	Store = true,
	Shop = true,
	Club = true,
	ClubInvite = true,
	Rewards = true,
	Houses = true,
	Mastery = true,
	Settings = true,
	Furniture = true,
	Secrets = true,
	CityEvent = true,
}

local UIController
local MinigameController
local BoostController

local fighting = false
-- Pour chaque menu tenu fermé : l'état qu'il doit retrouver à la fin du combat. Si un autre script le rallume
-- pendant le combat (fin d'une cinématique), on note qu'il le voulait allumé et on le referme.
local wanted: { [ScreenGui]: boolean } = {}
local watchers: { [ScreenGui]: RBXScriptConnection } = {}

local function hold(gui: Instance)
	if not gui:IsA("ScreenGui") or not MENU_GUIS[gui.Name] or wanted[gui] ~= nil then
		return
	end
	wanted[gui] = gui.Enabled
	gui.Enabled = false
	watchers[gui] = gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if fighting and gui.Enabled then
			wanted[gui] = true
			gui.Enabled = false
		end
	end)
end

local function releaseAll()
	for _, connection in watchers do
		connection:Disconnect()
	end
	table.clear(watchers)
	for gui, enabled in wanted do
		if gui.Parent then
			gui.Enabled = enabled
		end
	end
	table.clear(wanted)
end

local function update()
	local now = player:GetAttribute("InFight") == true
	if now == fighting then
		return
	end
	fighting = now
	if now and BoostController and BoostController.CloseBag then
		BoostController.CloseBag()
	end
	UIController.SetStatsHidden(now, "InFight")
	MinigameController.SetSideButtonsHidden(now, "InFight")
	MinigameController.SetPromptsBlocked(now, "InFight")
	if now then
		for _, gui in player:WaitForChild("PlayerGui"):GetChildren() do
			hold(gui)
		end
	else
		releaseAll()
	end
end

-- Un combat est-il en cours pour le joueur local ? (les raccourcis clavier des menus s'éteignent)
function FightHudController.IsFighting(): boolean
	return player:GetAttribute("InFight") == true
end

function FightHudController.Init(controllers)
	UIController = controllers.UIController
	MinigameController = controllers.MinigameController
	BoostController = controllers.BoostController
end

function FightHudController.Start()
	local playerGui = player:WaitForChild("PlayerGui")
	-- Un menu construit pendant le combat est rangé lui aussi
	playerGui.ChildAdded:Connect(function(gui)
		if fighting then
			hold(gui)
		end
	end)
	player:GetAttributeChangedSignal("InFight"):Connect(update)
	update()
end

return FightHudController
