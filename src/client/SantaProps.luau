-- Objets du combat de Swole Santa (D140), construits côté client en pièces simples (style low-poly, couleurs unies) :
-- le traîneau (charge et finale), les cadeaux qui tombent, la cloche dorée, le sucre d'orge boomerang, la boule de
-- neige géante. Tout est local : aucune collision, ni requête. Chaque fonction renvoie un Model posé à l'origine
-- (WorldPivot = identité) : on le place avec PivotTo.

local SantaProps = {}

local RED = Color3.fromRGB(205, 35, 45)
local DARK_RED = Color3.fromRGB(140, 20, 30)
local GOLD = Color3.fromRGB(255, 200, 70)
local WHITE = Color3.fromRGB(250, 250, 255)
local GREEN = Color3.fromRGB(40, 150, 70)
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- cylindre de Roblox : axe X -> vertical

local function piece(
	model: Model,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function newModel(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	return model
end

local function finish(model: Model, primary: BasePart): Model
	model.PrimaryPart = primary
	model.WorldPivot = CFrame.identity
	model.Parent = workspace
	return model
end

-- Traîneau (longueur sur X, avant vers -Z comme les modèles Roblox) ; le dessus du siège est à `SantaProps.SeatY`
SantaProps.SeatY = 2.6
function SantaProps.Sleigh(scale: number?): Model
	local k = scale or 1
	local model = newModel("SantaSleigh")
	local body = piece(model, Vector3.new(4.2, 1.8, 7) * k, CFrame.new(0, 1.9 * k, 0), RED)
	piece(model, Vector3.new(4.4, 0.3, 7.2) * k, CFrame.new(0, 2.85 * k, 0), GOLD, Enum.Material.Metal)
	-- Dossier haut et arrondi, à l'arrière
	piece(model, Vector3.new(4.2, 2.4, 0.6) * k, CFrame.new(0, 3.2 * k, 3.3 * k), RED)
	piece(
		model,
		Vector3.new(0.6, 4.4, 4.4) * k,
		CFrame.new(0, 4.3 * k, 3.3 * k) * UPRIGHT,
		DARK_RED,
		nil,
		Enum.PartType.Cylinder
	)
	-- Avant recourbé
	piece(
		model,
		Vector3.new(4.2, 1.2, 1.4) * k,
		CFrame.new(0, 2.3 * k, -3.8 * k) * CFrame.Angles(math.rad(35), 0, 0),
		RED
	)
	-- Patins dorés, recourbés à l'avant
	for _, sx in { -1, 1 } do
		local x = sx * 1.7 * k
		piece(model, Vector3.new(0.35, 0.35, 8.4) * k, CFrame.new(x, 0.3 * k, 0), GOLD, Enum.Material.Metal)
		piece(
			model,
			Vector3.new(0.35, 0.35, 1.8) * k,
			CFrame.new(x, 0.95 * k, -4.6 * k) * CFrame.Angles(math.rad(65), 0, 0),
			GOLD,
			Enum.Material.Metal
		)
		piece(
			model,
			Vector3.new(0.9, 0.9, 0.9) * k,
			CFrame.new(x, 1.7 * k, -4.9 * k),
			GOLD,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		for _, z in { -2.2, 2.2 } do
			piece(model, Vector3.new(0.3, 0.9, 0.3) * k, CFrame.new(x, 0.75 * k, z * k), GOLD, Enum.Material.Metal)
		end
	end
	-- Sac de cadeaux à l'arrière et grelots sur les côtés
	piece(
		model,
		Vector3.new(3, 3, 3) * k,
		CFrame.new(0, 4.1 * k, 2 * k),
		Color3.fromRGB(150, 100, 60),
		nil,
		Enum.PartType.Ball
	)
	for _, sx in { -1, 1 } do
		for _, z in { -2, 0, 2 } do
			piece(
				model,
				Vector3.new(0.55, 0.55, 0.55) * k,
				CFrame.new(sx * 2.25 * k, 2.3 * k, z * k),
				GOLD,
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
		end
	end
	return finish(model, body)
end

-- Cadeau (cube emballé, ruban et nœud dorés) ; posé sur le sol à l'origine
local GIFT_COLORS = { RED, GREEN, Color3.fromRGB(60, 110, 220), Color3.fromRGB(160, 70, 200) }
function SantaProps.Gift(size: number): Model
	local model = newModel("SantaGift")
	local color = GIFT_COLORS[math.random(#GIFT_COLORS)]
	local box = piece(model, Vector3.one * size, CFrame.new(0, size / 2, 0), color)
	piece(
		model,
		Vector3.new(size * 1.02, size * 1.02, size * 0.18),
		CFrame.new(0, size / 2, 0),
		GOLD,
		Enum.Material.Metal
	)
	piece(
		model,
		Vector3.new(size * 0.18, size * 1.02, size * 1.02),
		CFrame.new(0, size / 2, 0),
		GOLD,
		Enum.Material.Metal
	)
	for _, a in { -1, 1 } do
		piece(
			model,
			Vector3.new(size * 0.5, size * 0.12, size * 0.3),
			CFrame.new(a * size * 0.2, size * 1.08, 0) * CFrame.Angles(0, 0, a * math.rad(30)),
			GOLD,
			Enum.Material.Metal
		)
	end
	return finish(model, box)
end

-- Cloche dorée (point faible) : le haut à l'origine + 3 studs, battant rouge
function SantaProps.Bell(): Model
	local model = newModel("SantaBell")
	local dome =
		piece(model, Vector3.new(2.6, 2.6, 2.6), CFrame.new(0, 3.2, 0), GOLD, Enum.Material.Neon, Enum.PartType.Ball)
	piece(
		model,
		Vector3.new(0.5, 3.6, 3.6),
		CFrame.new(0, 2.2, 0) * UPRIGHT,
		GOLD,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	piece(
		model,
		Vector3.new(0.9, 0.9, 0.9),
		CFrame.new(0, 1.6, 0),
		RED,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	piece(model, Vector3.new(1.4, 0.5, 0.5), CFrame.new(0, 4.6, 0), RED)
	piece(model, Vector3.new(0.7, 0.7, 0.7), CFrame.new(-0.6, 4.75, 0), GREEN, nil, Enum.PartType.Ball)
	piece(model, Vector3.new(0.7, 0.7, 0.7), CFrame.new(0.6, 4.75, 0), GREEN, nil, Enum.PartType.Ball)
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 12
	light.Brightness = 2
	light.Parent = dome
	return finish(model, dome)
end

-- Sucre d'orge (couché, crosse vers +X) : rayures rouges et blanches
function SantaProps.Cane(length: number): Model
	local model = newModel("SantaCane")
	local shaft = piece(model, Vector3.new(length, 0.7, 0.7), CFrame.new(0, 0, 0), WHITE, nil, Enum.PartType.Cylinder)
	local stripes = math.floor(length / 1.2)
	for k = 0, stripes - 1 do
		local x = -length / 2 + (k + 0.5) * length / stripes
		piece(model, Vector3.new(0.35, 0.78, 0.78), CFrame.new(x, 0, 0), RED, nil, Enum.PartType.Cylinder)
	end
	-- Crosse : quelques segments en arc
	local r = 1.1
	for k = 1, 6 do
		local a = math.pi * k / 6
		local at = Vector3.new(length / 2 + math.sin(a) * r, 0, -r + math.cos(a) * r)
		piece(
			model,
			Vector3.new(0.75, 0.75, 0.75),
			CFrame.new(at),
			if k % 2 == 0 then RED else WHITE,
			nil,
			Enum.PartType.Ball
		)
	end
	return finish(model, shaft)
end

-- Boule de neige géante (avec un lutin pris dedans… seulement ses bottes qui dépassent)
function SantaProps.Snowball(radius: number): Model
	local model = newModel("SantaSnowball")
	local ball =
		piece(model, Vector3.one * radius * 2, CFrame.new(0, radius, 0), WHITE, Enum.Material.Snow, Enum.PartType.Ball)
	for _, sx in { -1, 1 } do
		piece(
			model,
			Vector3.new(0.6, 0.6, 1.3),
			CFrame.new(sx * 0.5, radius * 2 - 0.2, 0) * CFrame.Angles(math.rad(-20), 0, 0),
			GREEN
		)
	end
	return finish(model, ball)
end

-- Lanterne d'abri (tempête de neige) : poteau et flamme chaude, au centre d'un cercle sûr
function SantaProps.Lantern(): Model
	local model = newModel("SantaLantern")
	local pole =
		piece(model, Vector3.new(0.4, 6, 0.4), CFrame.new(0, 3, 0), Color3.fromRGB(40, 40, 45), Enum.Material.Metal)
	local flame = piece(
		model,
		Vector3.new(1.4, 1.6, 1.4),
		CFrame.new(0, 6.4, 0),
		Color3.fromRGB(255, 190, 90),
		Enum.Material.Neon
	)
	piece(model, Vector3.new(1.8, 0.3, 1.8), CFrame.new(0, 7.35, 0), Color3.fromRGB(40, 40, 45), Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Range = 16
	light.Brightness = 3
	light.Parent = flame
	return finish(model, pole)
end

return SantaProps
