-- Point d'entrée serveur : charge tous les services, puis appelle Init() et Start().
-- Init() sert à récupérer les autres services, Start() à brancher les événements.

local ORDER = {
	"DataService",
	"GuardService",
	"StatsService",
	"BodyService",
	"MinigameService",
	"SprintService",
	"ExerciseService",
	"BossService",
	"HelpService",
	"StyleService",
	"PropService",
	"DoorService",
	"PlotService",
	"SeasonService",
	"FurnitureService",
	"HouseService",
	"TravelService",
	"DayNightService",
	"SceneryService",
	"StatueService",
	"DisplayService",
	"VendorService",
	"MentorService",
	"TutorialService",
	"LookService",
	"BoostService",
	"SocialService",
	"EventService",
	"SettingsService",
	"SeatService",
	"WeeklyService",
	"DuelService",
	"ColosseumService",
	"PumpGodService",
	"SantaService",
	"AscensionService",
	"ShopTourService",
	"SecretService",
	"PurchaseService",
	"RewardsService",
	"MogRushService",
	"MasteryService",
	"DailyService",
	"ClubService",
	"BadgeAwardService",
	"DevService",
}

local services = {}
for _, name in ORDER do
	services[name] = require(script.Services[name])
end

for _, name in ORDER do
	local service = services[name]
	if service.Init then
		service.Init(services)
	end
end

for _, name in ORDER do
	local service = services[name]
	if service.Start then
		service.Start()
	end
end

print("[MOG LIFE] Serveur prêt")
