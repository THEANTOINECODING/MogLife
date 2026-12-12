-- Aide « Empiler les transats » (le maître-nageur débordé) : le joueur prend un transat sur le tas et le pose
-- vraiment en haut de la pile, un par répétition réussie ; la pile monte. Un raté glisse et tombe à côté (D37, D82).

local Ground = require(script.Parent.Parent.Ground)
local Props = require(script.Parent.Props)
local HelperStand = require(script.Parent.HelperStand)

local BeachChairs = {}
BeachChairs.__index = BeachChairs

local COLORS = {
	Color3.fromRGB(250, 120, 80),
	Color3.fromRGB(250, 200, 60),
	Color3.fromRGB(80, 170, 230),
	Color3.fromRGB(240, 240, 240),
}
local CHAIR = Vector3.new(2.6, 0.35, 4.2)
local LAYER = 0.42
local SIDE = 2.4 -- tas (à sa gauche) et pile (à sa droite), à côté de lui (studs)
local BACK = 0.6 -- un peu en arrière : la dalle du maître-nageur est devant lui
local SUPPLY = 4 -- transats visibles sur le tas (il ne s'épuise jamais) : on les prend à hauteur de genou
local DROPPED = 200 -- numéros des transats ratés, tombés au sol à côté de la pile (3 au plus, réutilisés)

-- Découpage d'un transport (u de 0 à 1) : se baisser et saisir, soulever au-dessus de la tête, poser, lâcher
local GRAB, LIFT, PLACE = 0.2, 0.5, 0.8

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 hors de [a, d], 1 entre b et c, transitions douces entre les deux
local function plateau(u: number, a: number, b: number, c: number, d: number): number
	return smooth((u - a) / (b - a)) * (1 - smooth((u - c) / (d - c)))
end

function BeachChairs.Stand(top: CFrame): CFrame
	return HelperStand.Around(top)
end

function BeachChairs.new(ctx)
	local self = setmetatable({ ctx = ctx, props = Props.new("BeachChairs"), chairs = {}, tilts = {} }, BeachChairs)
	-- Bassin au repos par rapport à la racine (pour se baisser en gardant les pieds au sol, comme le squat)
	local rig = ctx.rig
	local saved = table.clone(rig.pose)
	rig:Clear()
	self.lower = rig.root.CFrame:ToObjectSpace(rig:PartCFrame("LowerTorso"))
	rig.pose = saved
	return self
end

-- Le transat n° index (créé à la demande), aux couleurs alternées
function BeachChairs:Chair(index: number): Part
	local chair = self.chairs[index]
	if not chair then
		chair = self.props:Part(CHAIR, COLORS[(index - 1) % #COLORS + 1], Enum.Material.Fabric)
		self.chairs[index] = chair
	end
	return chair
end

function BeachChairs:Pose(
	_p: number,
	_shake: number,
	u: number,
	time: number,
	count: number,
	successes: number,
	miss: boolean?
)
	local ctx = self.ctx
	local rig, m = ctx.rig, ctx.measures
	local root = rig.root.CFrame
	local flatRoot = CFrame.new(root.Position.X, m.ground, root.Position.Z) * root.Rotation
	-- Le tas (à sa gauche) et la pile (à sa droite), un peu en arrière : jamais sur la dalle du maître-nageur,
	-- posés sur le vrai sol
	local function onGround(offset: Vector3): CFrame
		local at = flatRoot * CFrame.new(offset)
		local y = Ground.Height(at.Position) or m.ground
		return CFrame.new(at.X, y, at.Z) * at.Rotation
	end
	local stack = onGround(Vector3.new(SIDE, 0, BACK))
	local pile = onGround(Vector3.new(-SIDE, 0, BACK))
	local carrying = u > 0 and u < 1
	-- Une répétition ratée (Miss) : le transat glisse du haut de la pile et tombe à côté, il n'est pas posé
	local failing = carrying and miss == true
	-- La pile : seulement les transats réussis (celui qu'on porte n'est pas encore posé)
	local placed = math.max(successes - (if carrying and not failing then 1 else 0), 0)
	for index = 1, placed do
		local chair = self:Chair(index)
		self.tilts[index] = self.tilts[index] or (index % 3 - 1) * 0.06
		chair.CFrame = stack * CFrame.new(0, LAYER * (index - 0.5), 0) * CFrame.Angles(0, self.tilts[index], 0)
	end
	-- Le tas : toujours SUPPLY transats (moins celui qu'on vient de prendre). Celui du dessus a la couleur du
	-- transat qu'il va devenir : au moment de la prise, l'un remplace l'autre sans changement visible.
	local taken = carrying and u >= GRAB
	local fallen = DROPPED + count % 3
	local nextChair = if failing then fallen else placed + 1
	self:Chair(100 + SUPPLY).Color = self:Chair(nextChair).Color
	for slot = 1, SUPPLY do
		local chair = self:Chair(100 + slot)
		local shown = slot < SUPPLY or not taken
		chair.CFrame = if shown
			then pile * CFrame.new(0, LAYER * (slot - 0.5), 0) * CFrame.Angles(0, (slot % 2) * 0.08 - 0.04, 0)
			else pile * CFrame.new(0, -5, 0)
		chair.Transparency = if shown then 0 else 1
	end

	-- Trajet du transat : sur le tas -> au-dessus de sa tête -> en haut de la pile (courbe douce, sans arrêt)
	local from = pile * CFrame.new(0, LAYER * (SUPPLY - 0.5), 0)
	local to = stack * CFrame.new(0, LAYER * (placed + 0.5), 0)
	local overhead = flatRoot * CFrame.new(0, m.shoulderHeight + m.armLength * 0.6, -0.4)
	local k = smooth((u - GRAB) / (PLACE - GRAB))
	local held = from:Lerp(overhead, k):Lerp(overhead:Lerp(to, k), k)

	-- Corps : il se tourne vers le tas, puis vers la pile, puis revient ; il se baisse pour saisir et pour poser
	-- autant que la hauteur l'exige (bassin qui descend, buste penché, pieds à plat)
	local yaw = 0.5 * plateau(u, 0, GRAB, GRAB, LIFT) - 0.5 * plateau(u, LIFT, PLACE, PLACE, 1)
	local handRest = m.shoulderHeight - m.armLength * 0.9
	local function depth(target: CFrame): number
		return math.clamp(handRest - (target.Y - m.ground) + CHAIR.Y, 0, m.legLength * 0.45)
	end
	local crouch = 0
	if carrying then
		crouch = depth(from) * plateau(u, 0, GRAB, GRAB, 0.38) + depth(to) * plateau(u, 0.62, PLACE, PLACE, 1)
	end
	local lean = if m.legLength > 0 then crouch / (m.legLength * 0.45) else 0
	local lower = root * self.lower
	rig:Place(
		"LowerTorso",
		CFrame.new(lower.Position - root.UpVector * crouch - root.LookVector * crouch * 0.4)
			* lower.Rotation
			* CFrame.Angles(-0.3 * lean, 0, 0)
	)
	rig:Set("Waist", CFrame.Angles(-0.1 - 0.35 * lean, yaw, 0))
	rig:PlantFeet(nil, nil)

	if not carrying then
		return -- les transats ratés restent au sol, là où ils sont tombés
	end
	-- Mains : elles partent du repos, saisissent le transat par dessous, le gardent, puis le lâchent et reviennent
	local hold = plateau(u, 0.04, GRAB, PLACE, 0.96)
	-- Direction du transat vue du joueur, penchée vers l'avant : quand le transat passe au-dessus de sa tête, elle
	-- tourne en continu (sans le terme vers l'avant, elle s'annulait puis basculait d'un coup : saut de la prise)
	local toChair = (held.Position - root.Position) * Vector3.new(1, 0, 1) + root.LookVector * 1.2
	toChair = if toChair.Magnitude > 0.05 then toChair.Unit else root.LookVector
	local edge = held.Position - toChair * (CHAIR.X * 0.5 - 0.2) - held.UpVector * (CHAIR.Y * 0.5 + 0.15)
	local along = held.LookVector
	local tremble = if failing then math.sin(time * 40) * 0.05 * smooth((u - LIFT) / 0.1) else 0
	for _, sx in { -1, 1 } do
		local side = if sx < 0 then "Left" else "Right"
		local grip = edge + along * sx * 0.8 + Vector3.new(0, tremble, 0)
		-- Coudes vers l'arrière et l'extérieur : jamais dans l'axe du bras, même transat au-dessus de la tête
		rig:Grip(side .. "Arm", grip, -root.LookVector + root.RightVector * sx * 0.6)
		-- Saisie et lâcher : on fond les rotations du bras depuis le repos (et non la cible de la main, sinon le bras
		-- se vrille d'un coup en passant du repos à la prise)
		if hold < 1 then
			for _, joint in { "Shoulder", "Elbow", "Wrist" } do
				local name = side .. joint
				rig:Set(name, CFrame.new():Lerp(rig.pose[name] or CFrame.new(), hold))
			end
		end
	end
	-- Pendant le transport, le transat suit les vraies mains (aucun écart si un bras court ne l'atteint pas)
	local inHands = plateau(u, GRAB - 0.02, GRAB + 0.06, PLACE - 0.06, PLACE)
	local palms = (rig:Palm("Left") + rig:Palm("Right")) / 2
	local carried = held + (palms - edge) * inHands
	local chair = self:Chair(nextChair)
	chair.Transparency = if u < GRAB then 1 else 0 -- avant la prise, c'est le transat du dessus du tas qu'on voit
	if failing and u > 0.6 then
		-- Il glisse du haut de la pile et tombe au sol, de travers (chacun à sa place)
		local fall = math.clamp((u - 0.6) / 0.4, 0, 1)
		local spot = fallen - DROPPED
		local ground = stack
			* CFrame.new(1.4 + spot * 0.5, LAYER * 0.5, 1.6 - spot * 0.9)
			* CFrame.Angles(0.5, 0.9 - spot * 0.4, 0.35)
		chair.CFrame = carried:Lerp(ground, fall * fall)
	else
		chair.CFrame = if u < GRAB then from else carried
	end
end

function BeachChairs:Destroy()
	self.props:Destroy()
end

return BeachChairs
