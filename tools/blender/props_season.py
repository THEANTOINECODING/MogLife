"""
SWOLE POLE, le village de Noël (D140, design/02_MECANIQUES/SAISONS.md) : décors 3D de la zone de saison.
Low poly soigné, palette commune + cases de Noël. Chaque bâtiment est découpé en pièces selon la matière Roblox
qu'elle recevra à l'installation (tools/install_props.luau, fin du nom de la pièce) :
  (rien)    texture palette (bois, pain d'épices, tuiles, sucre d'orge…)
  _Snow     matière Snow, blanc bleuté (neige des toits, congères)
  _Ice      matière Glacier, bleu glacier translucide (glaçons, patinoire, statues de glace)
  _Glow     Neon chaud (fenêtres éclairées, lanternes, étoile)
  _Gold     Foil doré (boules, étoile, garnitures)
  _Bulb1…4  Neon rouge / vert / jaune / bleu : les guirlandes ; le client (SeasonController) fait tourner les
            couleurs des 4 groupes : elles clignotent sans aucun coût par ampoule.

Repère de conception : centre du village à l'origine, z = 0 = le sol, la ville (et la porte) vers -Y. La carte
(tools/seasons/christmas.py) pose chaque pièce à sa place (season_manifest.json : centre et bas de chaque pièce).
Les petits décors répétés (sapins, lanternes, bonshommes, chalets…) sont construits à l'origine et posés plusieurs
fois par la carte.

À exécuter après props_lib.py : build_season(Props(pal, "Props_Season", ...)), voir export_season.py.
"""

LAYOUT = {
    "gate_y": -147.7,  # entre les deux bouts du Mur des Colosses (tools/seasons/christmas.py le vérifie)
    "gate_half": 26.1,  # centre des tours du portail = bouts du mur
    "gate_tower_r": 8.5,
    "gate_spring": 34.0,  # naissance de l'arche du portail
    "lane_end": -46.0,
    "lane_width": 12.0,
    "plaza": (0.0, -14.0),
    "plaza_r": 30.0,
    "workshop": (-64.0, -6.0),
    "stable": (64.0, -6.0),
    "elf_stage": (-40.0, -6.0),
    "reindeer_stage": (40.0, -6.0),
    "rink": (0.0, 70.0),
    "rink_r": 32.0,
    "santa_stage": (0.0, 31.0),
    "stage_top": 2.2,  # dessus des estrades (la dalle BossSpot se pose dessus)
}
LY = LAYOUT
BULBS = ("_Bulb1", "_Bulb2", "_Bulb3", "_Bulb4")


def season_palette(pal):
    """Cases de Noël (ajoutées à la fin de la palette commune : les autres décors ne bougent pas)."""
    for name, hexa in (
        ("ginger", "b86a34"), ("gingerdark", "8a4a22"), ("gingerlight", "d48c4c"), ("icing", "fffaf2"),
        ("candyred", "d8232f"), ("candywhite", "fbf6f0"), ("candygreen", "2f9e4c"), ("gumred", "e8394a"),
        ("gumgreen", "4cc06a"), ("gumyellow", "f6d040"), ("gumblue", "4a8ff0"), ("gumpurple", "a45ad8"),
        ("barnred", "a3302b"), ("barnreddark", "7a2220"), ("barnwhite", "efe8dc"), ("roofslate", "4c4a58"),
        ("pinedark", "1f5a3c"), ("pine", "2c7a4c"), ("pinelight", "3f9a5e"), ("trunk", "6a4428"),
        ("hay", "e2c06a"), ("haydark", "b8963e"), ("cobble", "9aa4b4"), ("cobbledark", "7a8496"),
        ("rinkboard", "c8343a"), ("rinkboardw", "f4f0ea"), ("cocoa", "6a3c22"), ("cookie", "d8a060"),
        ("ribbongold", "f0c040"), ("giftred", "d23a3a"), ("giftblue", "3a6ad8"), ("giftgreen", "3aa85a"),
        ("giftpurple", "8a4ad0"), ("snowshade", "dce8f4"), ("coal", "26262c"), ("carrotnose", "f2862a"),
        ("scarfred", "c8282e"), ("scarfgreen", "2a8a4a"), ("lanternmetal", "2c3a34"), ("santared", "c4202a"),
        ("fur", "f6f2ea"), ("leather", "3a2418"), ("brass", "c89a3c"), ("woodwarm", "9a6438"),
        ("stonegrey", "8e8e96"), ("stonedark", "6a6a74"),
    ):
        pal.color(name, hexa, 0.025)

    # Tuiles en écailles de pain d'épices (toits de l'atelier) et bardage de la grange
    def scales(x, y):
        row = y // 8
        cx = (x + (4 if row % 2 else 0)) % 8
        d = ((cx - 4) ** 2 + (y % 8 - 7) ** 2) ** 0.5
        base = hexrgb("9a5a2a") if d < 4.2 else hexrgb("6e3c18")
        return base

    pal.pattern("gingertiles", scales)

    def planks_red(x, y):
        c = hexrgb("a3302b") if (x % 8) else hexrgb("6e1e1a")
        return mix(c, hexrgb("8a2622"), 0.15 * ((y * 7 + x // 8 * 13) % 5) / 4)

    pal.pattern("barnplanks", planks_red)

    def cobbles(x, y):
        row = y // 6
        cx = (x + (5 if row % 2 else 0)) % 10
        edge = cx in (0, 9) or y % 6 in (0, 5)
        return hexrgb("6c7686") if edge else mix(hexrgb("a8b2c2"), hexrgb("8a94a6"), ((x // 10 + row) % 3) / 3)

    pal.pattern("cobbles", cobbles)


# ------------------------------------------------------------------ assemblage par matière
class Kit:
    """Pièces d'un décor rangées par matière (suffixe du nom de la pièce exportée)."""

    def __init__(self):
        self.parts = {}

    def add(self, bm, spec="white", suffix=""):
        self.parts.setdefault(suffix, []).append((bm, spec))
        return bm

    def bulb(self, center, k, r=0.32):
        return self.add(ico(center, r, 1), "white", BULBS[k % 4])

    def emit(self, P, name):
        made = []
        for suffix, parts in self.parts.items():
            made.append(P.prop(name + suffix, parts))
        return made


def tf(bm, yaw=0.0, at=(0, 0, 0)):
    """Tourne (degrés, autour de Z) puis déplace : pour construire un objet à l'origine et le poser."""
    if yaw:
        rotate(bm, yaw, "Z")
    return move(bm, at)


def striped_tube(K, pts, radius, sides=8, stripes=3, twist=1.6, colors=("candyred", "candywhite"), radius_end=None):
    """Tube à rayures en spirale (sucre d'orge) le long d'une suite de points."""
    n = len(pts)
    rings = []
    length = 0.0
    lens = [0.0]
    for i in range(1, n):
        length += (Vector(pts[i]) - Vector(pts[i - 1])).length
        lens.append(length)
    for i, p in enumerate(pts):
        p = Vector(p)
        a = (Vector(pts[min(i + 1, n - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
        side = a.cross(Vector((0, 0, 1)) if abs(a.z) < 0.95 else Vector((1, 0, 0))).normalized()
        up = a.cross(side)
        t = lens[i] / (length or 1)
        r = radius + ((radius_end if radius_end is not None else radius) - radius) * t
        rings.append([p + (side * math.cos(2 * math.pi * j / sides) + up * math.sin(2 * math.pi * j / sides)) * r
                      for j in range(sides)])
    groups = {c: bmesh.new() for c in colors}
    for i in range(n - 1):
        for j in range(sides):
            jj = (j + 1) % sides
            phase = (j / sides * stripes + lens[i] / (radius * 2 * math.pi) * twist * stripes)
            col = colors[int(math.floor(phase * 2)) % 2]
            bm = groups[col]
            vs = [bm.verts.new(v) for v in (rings[i][j], rings[i][jj], rings[i + 1][jj], rings[i + 1][j])]
            bm.faces.new(vs)
    cap = groups[colors[1]]
    cap.faces.new([cap.verts.new(v) for v in reversed(rings[0])])
    cap.faces.new([cap.verts.new(v) for v in rings[-1]])
    for c, bm in groups.items():
        K.add(_finish(bm), c)


def cane_points(height, hook, base=(0, 0, 0), yaw=0.0, steps=10):
    """Points d'un sucre d'orge : tige droite puis crosse (demi-cercle vers +X)."""
    n = max(3, int(height / 0.35))
    pts = [(0, 0, height * k / n) for k in range(n + 1)]
    for i in range(1, steps + 1):
        a = math.pi * i / steps
        pts.append((hook - math.cos(a) * hook, 0, height + math.sin(a) * hook))
    pts.append((hook * 2, 0, height - hook * 0.5))
    m = Matrix.Rotation(math.radians(yaw), 3, "Z")
    return [tuple(m @ Vector(p) + Vector(base)) for p in pts]


def candy_cane(K, base, height, radius, yaw=0.0):
    striped_tube(K, cane_points(height, radius * 2.6, base, yaw), radius, sides=10, stripes=2, twist=1.2)


def icicles(K, p0, p1, count, length=1.4, seed=3):
    """Rangée de glaçons sous une gouttière, de p0 à p1."""
    r = random.Random(seed)
    for k in range(count):
        t = (k + 0.5) / count
        p = Vector(p0).lerp(Vector(p1), t)
        ln = length * r.uniform(0.45, 1.0)
        bm = cone((0, 0, 0), 0.18 * r.uniform(0.8, 1.2), ln, 5)
        rotate(bm, 180, "X")
        K.add(move(bm, (p.x, p.y, p.z)), "white", "_Ice")


def garland(K, pts, bulbs_every=1.4, sag=0.6, k0=0, wire=True, r=0.28):
    """Guirlande lumineuse qui pend entre des points (fil sombre + ampoules des 4 couleurs)."""
    k = k0
    for i in range(len(pts) - 1):
        a, b = Vector(pts[i]), Vector(pts[i + 1])
        n = max(2, int((b - a).length / bulbs_every))
        prev = None
        for j in range(n + 1):
            t = j / n
            p = a.lerp(b, t) - Vector((0, 0, math.sin(t * math.pi) * sag))
            if wire and prev is not None:
                K.add(segment(prev, p, 0.05, 4), "pinedark")
            if j < n:
                K.bulb((p.x, p.y, p.z - 0.25), k, r)
                k += 1
            prev = p
    return k


def gift_box(K, center, size, color, ribbon="ribbongold", yaw=0.0):
    w, d, h = size
    cx, cy, cz = center
    parts = [
        (box((0, 0, h / 2), (w, d, h), bevel=0.06), color),
        (box((0, 0, h / 2), (w + 0.06, d * 0.16, h + 0.06)), ribbon),
        (box((0, 0, h / 2), (w * 0.16, d + 0.06, h + 0.06)), ribbon),
    ]
    for s in (-1, 1):
        loop = torus((0, 0, 0), min(w, d) * 0.16, min(w, d) * 0.06, 8, 4, axis="X")
        rotate(loop, 25 * s, "Y")
        parts.append((move(loop, (s * min(w, d) * 0.15, 0, h + min(w, d) * 0.12)), ribbon))
    for bm, spec in parts:
        K.add(tf(bm, yaw, (cx, cy, cz)), spec)


# ------------------------------------------------------------------ sapins
def pine_tree(K, base, height, seed=1, snow=True, bulbs=False, ornaments=False, star=False, k0=0, tiers=None):
    """Sapin en étages de branches tombantes (cônes festonnés), neige au bout des branches."""
    r = random.Random(seed)
    bx, by, bz = base
    tiers = tiers or max(4, int(height / 3.2))
    K.add(cylinder((bx, by, bz), height * 0.05, height * 0.22, 7, radius_top=height * 0.035), "trunk")
    k = k0
    for i in range(tiers):
        t = i / tiers
        z0 = bz + height * (0.14 + 0.78 * t)
        rad = height * (0.36 * (1 - t) + 0.06)
        h = height * 0.26
        sides = 10 if height > 12 else 8
        # Feston : alternance de rayon pour des pointes de branches
        bm = bmesh.new()
        ring = []
        for j in range(sides * 2):
            a = 2 * math.pi * j / (sides * 2) + r.uniform(-0.05, 0.05) + i * 0.4
            rr = rad * (1.0 if j % 2 == 0 else 0.72)
            ring.append(bm.verts.new((bx + math.cos(a) * rr, by + math.sin(a) * rr, z0 - (0.35 if j % 2 == 0 else 0) * h)))
        tip = bm.verts.new((bx, by, z0 + h))
        for j in range(len(ring)):
            bm.faces.new((ring[j], ring[(j + 1) % len(ring)], tip))
        bm.faces.new(list(reversed(ring)))
        K.add(_finish(bm), ("pinedark", "pine", "pinelight")[i % 3])
        if snow:
            for j in range(0, sides * 2, 2):
                if r.random() < 0.75:
                    a = 2 * math.pi * j / (sides * 2) + i * 0.4
                    rr = rad * 0.82
                    K.add(ico((bx + math.cos(a) * rr, by + math.sin(a) * rr, z0 - 0.18 * h + h * 0.18),
                              rad * 0.16, 1, 0.2, seed * 31 + i * 7 + j, squash=0.45), "snow", "_Snow")
        if bulbs:
            n = max(6, int(rad * 2.2))
            for j in range(n):
                a = 2 * math.pi * (j + 0.5) / n + i * 0.9
                rr = rad * 0.9
                K.bulb((bx + math.cos(a) * rr, by + math.sin(a) * rr, z0 - 0.25 * h), k, max(0.3, height * 0.014))
                k += 1
        if ornaments:
            n = max(4, int(rad * 1.2))
            for j in range(n):
                a = 2 * math.pi * j / n + i * 1.7 + 0.3
                rr = rad * 0.7
                K.add(sphere((bx + math.cos(a) * rr, by + math.sin(a) * rr, z0 - 0.05 * h + r.uniform(0, 0.2) * h),
                             max(0.35, height * 0.02), 8, 6), "white", "_Gold" if j % 2 else BULBS[(i + j) % 4])
    if star:
        top = bz + height * (0.14 + 0.78 * (tiers - 1) / tiers) + height * 0.26
        star_mesh(K, (bx, by, top + height * 0.05), height * 0.085)
    return k


def star_mesh(K, center, size):
    """Étoile à 5 branches épaisse (Neon doré)."""
    bm = bmesh.new()
    outer, inner = size, size * 0.45
    front, back = [], []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        rr = outer if i % 2 == 0 else inner
        front.append(bm.verts.new((math.cos(a) * rr, -size * 0.18, math.sin(a) * rr)))
        back.append(bm.verts.new((math.cos(a) * rr, size * 0.18, math.sin(a) * rr)))
    cf = bm.verts.new((0, -size * 0.32, 0))
    cb = bm.verts.new((0, size * 0.32, 0))
    for i in range(10):
        j = (i + 1) % 10
        bm.faces.new((front[i], front[j], cf))
        bm.faces.new((back[j], back[i], cb))
        bm.faces.new((front[j], front[i], back[i], back[j]))
    K.add(move(_finish(bm), center), "white", "_Glow")


# ------------------------------------------------------------------ petits décors répétés
def build_small(P):
    # Sapins de la forêt (3 silhouettes)
    for name, h, seed in (("Season_PineA", 18, 3), ("Season_PineB", 14, 7), ("Season_PineC", 22, 11)):
        K = Kit()
        pine_tree(K, (0, 0, 0), h, seed)
        K.emit(P, name)
    # Lanterne de Noël
    K = Kit()
    K.add(cylinder((0, 0, 0), 0.7, 0.4, 8), "lanternmetal")
    K.add(cylinder((0, 0, 0.4), 0.22, 6.2, 8, radius_top=0.16), "lanternmetal")
    K.add(torus((0, 0, 3.2), 0.32, 0.08, 8, 4), "brass")
    for s in (-1, 1):
        K.add(segment((0, 0, 6.2), (s * 1.2, 0, 6.6), 0.08, 4), "lanternmetal")
    K.add(box((0, 0, 7.4), (1.3, 1.3, 1.6), taper=0.85), "lanternmetal")
    K.add(box((0, 0, 7.4), (1.1, 1.36, 1.3)), "white", "_Glow")
    K.add(box((0, 0, 7.4), (1.36, 1.1, 1.3)), "white", "_Glow")
    K.add(cone((0, 0, 8.2), 1.05, 0.9, 4), "lanternmetal")
    K.add(sphere((0, 0, 9.2), 0.18, 6, 4), "brass")
    K.add(ico((0, 0, 8.55), 0.55, 1, 0.1, 5, squash=0.5), "snow", "_Snow")
    for j in range(5):
        a = j * 2 * math.pi / 5
        K.add(ico((math.cos(a) * 0.35, math.sin(a) * 0.35 - 0.0, 6.0), 0.3, 1, 0.1, j), "pine")
    K.add(sphere((0, -0.4, 5.85), 0.2, 6, 4), "gumred")
    K.emit(P, "Season_Lantern")
    # Bonhomme de neige bodybuildé (double biceps)
    K = Kit()
    snowman_mesh(K)
    K.emit(P, "Season_Snowman")
    # Sucre d'orge géant planté
    K = Kit()
    candy_cane(K, (0, 0, 0), 5.0, 0.32)
    K.emit(P, "Season_Cane")
    # Tas de cadeaux
    for name, seed in (("Season_GiftsA", 2), ("Season_GiftsB", 9)):
        K = Kit()
        r = random.Random(seed)
        cols = ("giftred", "giftblue", "giftgreen", "giftpurple")
        spots = [(0, 0, 0, 2.4), (2.4, 0.4, 0, 1.8), (-2.2, 0.6, 0, 1.6), (0.6, -2.0, 0, 1.5), (0.3, 0.2, 2.4, 1.4)]
        for i, (x, y, z, s) in enumerate(spots):
            gift_box(K, (x, y, z), (s * r.uniform(0.9, 1.2), s * r.uniform(0.9, 1.2), s * r.uniform(0.7, 1.1)),
                     cols[(i + seed) % 4], "ribbongold" if i % 2 else "icing", yaw=r.uniform(-30, 30))
        K.emit(P, name)
    # Banc enneigé
    K = Kit()
    for s in (-1, 1):
        K.add(box((s * 2.2, 0, 0.9), (0.3, 1.4, 1.8)), "lanternmetal")
    for j in range(3):
        K.add(box((0, -0.45 + j * 0.45, 1.8), (5.4, 0.36, 0.16), bevel=0.04), "woodwarm")
    for j in range(2):
        K.add(box((0, 0.7, 2.4 + j * 0.5), (5.4, 0.14, 0.36), bevel=0.04), "woodwarm")
    K.add(box((0, 0, 1.95), (5.2, 1.2, 0.18), bevel=0.08), "snow", "_Snow")
    K.emit(P, "Season_Bench")
    # Barrière en bois enneigée (8 studs)
    K = Kit()
    for x in (-4, 0, 4):
        K.add(box((x, 0, 1.3), (0.5, 0.5, 2.6), bevel=0.05), "woodwarm")
        K.add(ico((x, 0, 2.75), 0.38, 1, 0.1, int(x) + 9, squash=0.6), "snow", "_Snow")
    for z in (1.0, 2.0):
        K.add(box((0, 0, z), (8.4, 0.24, 0.36), bevel=0.04), "woodwarm")
    K.add(box((0, 0, 2.22), (8.2, 0.34, 0.16), bevel=0.06), "snow", "_Snow")
    K.emit(P, "Season_Fence")
    # Congères (amas de neige au sol)
    for name, seed in (("Season_DriftA", 4), ("Season_DriftB", 8)):
        K = Kit()
        r = random.Random(seed)
        for i in range(6):
            K.add(ico((r.uniform(-4, 4), r.uniform(-2, 2), 0), r.uniform(1.6, 2.8), 1, 0.2, seed + i, squash=0.45),
                  "snow", "_Snow")
        K.emit(P, name)
    # Chalet du marché de Noël (2 variantes : chocolat chaud, biscuits)
    for name, goods in (("Season_ChaletCocoa", "cocoa"), ("Season_ChaletCookies", "cookie")):
        K = Kit()
        chalet(K, goods)
        K.emit(P, name)
    # Statue de glace musclée (pose de pectoraux)
    K = Kit()
    ice_statue(K)
    K.emit(P, "Season_IceStatue")


def snowman_mesh(K):
    s = 1.0
    K.add(ico((0, 0, 1.7), 1.9, 2, 0.04, 1, squash=0.9), "snow", "_Snow")
    K.add(ico((0, 0, 4.3), 1.6, 2, 0.03, 2), "snow", "_Snow")
    for sx in (-1, 1):
        K.add(ico((sx * 0.68, -1.05, 4.7), 0.95, 1, 0.03, 3 + sx, squash=0.75), "snow", "_Snow")   # pectoraux
        K.add(ico((sx * 1.7, 0, 5.2), 0.95, 1, 0.03, 5 + sx), "snow", "_Snow")                     # épaules
        K.add(ico((sx * 2.55, -0.1, 5.75), 0.9, 1, 0.04, 7 + sx), "snow", "_Snow")                 # biceps
        K.add(ico((sx * 2.65, -0.2, 6.8), 0.62, 1, 0.04, 9 + sx), "snow", "_Snow")                 # avant-bras
        K.add(sphere((sx * 2.65, -0.25, 7.55), 0.5, 6, 4), "scarfred")                              # moufle
        K.add(sphere((sx * 0.32, -1.18, 6.95), 0.13, 6, 4), "coal")                                 # yeux
        K.add(segment((sx * 0.55, -1.18, 7.22), (sx * 0.12, -1.24, 7.12), 0.07, 4), "coal")        # sourcils froncés
    K.add(ico((0, 0, 6.65), 1.05, 2, 0.02, 11), "snow", "_Snow")
    K.add(cone((0, -1.0, 6.75), 0.18, 1.2, 6), "carrotnose")
    bm = K.parts[""][-1][0]
    rotate(bm, 90, "X", (0, -1.0, 6.75))
    for k in range(5):
        K.add(sphere((-0.5 + k * 0.25, -1.0, 6.3 - abs(k - 2) * -0.06), 0.08, 5, 3), "coal")       # sourire
    for k in range(3):
        K.add(sphere((0, -1.55, 3.8 - k * 0.65), 0.17, 6, 4), "coal")
    K.add(torus((0, 0, 5.75), 1.0, 0.28, 12, 5), "scarfred")
    K.add(box((0.55, -0.95, 5.0), (0.5, 0.18, 1.3), bevel=0.05), "scarfred")
    K.add(torus((0, 0, 7.2), 0.98, 0.16, 12, 4), "giftblue")                                       # bandeau
    K.add(cylinder((0, 0, 7.45), 0.85, 0.12, 12), "coal")
    K.add(cylinder((0, 0, 7.5), 0.55, 1.1, 12), "coal")                                             # haut-de-forme
    K.add(cylinder((0, 0, 7.72), 0.57, 0.2, 12), "scarfred")
    # Haltère en bâton planté à côté
    K.add(segment((1.9, 0.9, 0), (2.4, 1.1, 2.6), 0.1, 5), "trunk")


def chalet(K, goods):
    """Chalet de marché (8 × 5, comptoir vers -Y), toit enneigé, guirlande, auvent de branches."""
    w, d, h = 8.0, 5.0, 5.4
    K.add(box((0, 0, 0.2), (w + 0.4, d + 0.4, 0.4)), "stonegrey")
    K.add(box((0, d / 2 - 0.2, h / 2 + 0.4), (w, 0.4, h), bevel=0.04), "woodwarm")
    for s in (-1, 1):
        K.add(box((s * (w / 2 - 0.2), 0, h / 2 + 0.4), (0.4, d, h), bevel=0.04), "woodwarm")
    K.add(box((0, -d / 2 + 0.25, 1.6), (w, 0.5, 2.4), bevel=0.04), "woodwarm")          # bas du comptoir
    K.add(box((0, -d / 2 + 0.1, 2.9), (w + 0.2, 1.0, 0.24), bevel=0.04), "wooddark")    # comptoir
    K.add(box((0, -d / 2 + 0.25, h + 0.1), (w, 0.5, 0.8)), "woodwarm")                  # linteau
    K.add(box((0, 0.6, 3.6), (w - 1.2, 0.2, 2.0)), "white", "_Glow")                      # fond éclairé
    # Toit à deux pentes (planches) et neige
    rise = 2.6
    sl = math.degrees(math.atan2(rise, w / 2 + 0.8))
    ln = math.hypot(rise, w / 2 + 0.8)
    for s in (-1, 1):
        bm = box((0, 0, 0), (ln, d + 1.6, 0.3))
        rotate(bm, s * sl, "Y")
        K.add(move(bm, (s * (w / 4 + 0.4), 0, h + 0.4 + rise / 2 + 0.15)), "wooddark")
        sn = box((0, 0, 0), (ln - 0.2, d + 1.4, 0.4), bevel=0.15)
        rotate(sn, s * sl, "Y")
        K.add(move(sn, (s * (w / 4 + 0.4), 0, h + 0.4 + rise / 2 + 0.45)), "snow", "_Snow")
    tri = extrude([(-w / 2, 0), (w / 2, 0), (0, rise)], 0.4, y0=-d / 2 + 0.2)
    back = copy(tri)
    K.add(move(tri, (0, 0, h + 0.4)), "woodwarm")
    K.add(move(back, (0, d - 0.6, h + 0.4)), "woodwarm")
    icicles(K, (-w / 2 - 0.4, -d / 2 - 0.8, h + 0.2), (w / 2 + 0.4, -d / 2 - 0.8, h + 0.2), 10, 1.0, 5)
    garland(K, [(-w / 2, -d / 2 - 0.6, h + 0.3), (0, -d / 2 - 0.6, h + 0.6), (w / 2, -d / 2 - 0.6, h + 0.3)], 0.9, 0.5)
    # Marchandise
    if goods == "cocoa":
        for i in range(6):
            x = -3 + i * 1.2
            K.add(cylinder((x, -d / 2 + 0.1, 3.02), 0.3, 0.55, 8), "candywhite")
            K.add(cylinder((x, -d / 2 + 0.1, 3.5), 0.26, 0.06, 8), "cocoa")
            K.add(sphere((x + 0.1, -d / 2 + 0.1, 3.62), 0.13, 6, 4), "icing")
        K.add(cylinder((2.6, 1.0, 0.4), 0.9, 2.6, 10), "copper")
        K.add(cone((2.6, 1.0, 3.0), 0.9, 0.7, 10), "copper")
    else:
        for i in range(7):
            x = -3.2 + i * 1.05
            K.add(cylinder((x, -d / 2 + 0.1, 3.02), 0.42, 0.12, 8), "cookie")
            K.add(cylinder((x, -d / 2 + 0.1, 3.14), 0.3, 0.04, 8), ("gumred", "gumgreen", "icing")[i % 3])
        for i in range(3):
            K.add(box((-2 + i * 2, 1.0, 1.6), (1.6, 1.0, 2.4)), "gingerlight")
    # Sapins miniatures et cadeaux aux angles
    for s in (-1, 1):
        pine_tree(K, (s * (w / 2 + 1.0), -d / 2 - 0.4, 0), 3.4, 3 + s, snow=True)


def ice_statue(K):
    """Statue de glace d'un bodybuilder en pose « most muscular », sur un socle de neige."""
    K.add(cylinder((0, 0, 0), 2.6, 1.2, 10, radius_top=2.3), "snow", "_Snow")
    z = 1.2
    ice = lambda bm: K.add(bm, "white", "_Ice")
    for s in (-1, 1):
        ice(segment((s * 0.7, 0, z), (s * 0.85, 0, z + 2.8), 0.55, 7, 0.75))            # jambes
        ice(segment((s * 0.85, 0, z + 2.8), (s * 0.75, 0, z + 5.0), 0.8, 7, 0.95))
    ice(sphere((0, 0, z + 5.4), (1.5, 1.0, 0.9), 10, 6))                                     # bassin
    ice(sphere((0, 0, z + 6.6), (1.4, 0.95, 1.2), 10, 6))                                    # abdos
    ice(sphere((0, 0.1, z + 8.0), (2.3, 1.2, 1.3), 10, 6))                                   # cage + dorsaux
    for s in (-1, 1):
        ice(sphere((s * 0.85, -0.75, z + 8.2), (0.95, 0.6, 0.75), 8, 6))                     # pectoraux
        ice(sphere((s * 2.2, 0, z + 8.8), 0.95, 8, 6))                                        # épaules
        ice(segment((s * 2.4, 0, z + 8.6), (s * 1.6, -1.2, z + 7.4), 0.75, 7, 0.6))           # bras vers l'avant
        ice(sphere((s * 2.1, -0.6, z + 8.0), 0.85, 8, 6))                                     # biceps
        ice(segment((s * 1.6, -1.2, z + 7.4), (s * 0.5, -1.4, z + 6.8), 0.55, 7, 0.5))        # avant-bras
        ice(sphere((s * 0.45, -1.45, z + 6.8), 0.5, 6, 4))                                    # poings joints
        ice(sphere((s * 1.0, 0.2, z + 9.4), (0.9, 0.8, 0.7), 8, 6))                           # trapèzes
    ice(segment((0, 0, z + 9.2), (0, -0.1, z + 10.2), 0.6, 7))
    ice(sphere((0, -0.2, z + 10.8), (0.75, 0.8, 0.9), 8, 6))


# ------------------------------------------------------------------ grands éléments posés à leur place
def arch_ring(K, center, r_in, r_out, depth, a0, a1, steps, spec, suffix=""):
    """Arc épais (vu de face, dans le plan XZ) : anneau de r_in à r_out, de l'angle a0 à a1 (radians)."""
    cx, cy, cz = center
    bm = bmesh.new()
    rows = []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        c, sn = math.cos(a), math.sin(a)
        rows.append([bm.verts.new((cx + c * r, cy + d, cz + sn * r))
                     for r, d in ((r_in, -depth / 2), (r_out, -depth / 2), (r_out, depth / 2), (r_in, depth / 2))])
    for i in range(steps):
        for j in range(4):
            jj = (j + 1) % 4
            bm.faces.new((rows[i][j], rows[i][jj], rows[i + 1][jj], rows[i + 1][j]))
    bm.faces.new(rows[0])
    bm.faces.new(list(reversed(rows[-1])))
    return K.add(_finish(bm), spec, suffix)


def build_gate(P):
    """Portail monumental de Swole Pole (D140 v2), entre les deux bouts du Mur des Colosses : deux tours sucre
    d'orge coiffées d'un sapin décoré, arche de glace cerclée d'or, linteau en pain d'épices surmonté d'un haltère
    doré géant et de l'étoile, couronne et cloche au milieu, sucres d'orge géants et deux bonshommes de neige gardiens."""
    K = Kit()
    y = LY["gate_y"]
    half = LY["gate_half"]  # centre des tours = bouts du mur
    R = LY["gate_tower_r"]
    spring = LY["gate_spring"]  # naissance de l'arche
    inner = half - R  # demi-ouverture entre les tours
    for s in (-1, 1):
        cx = s * half
        # Socle octogonal enneigé
        K.add(cylinder((cx, y, 0), R + 2.5, 5, 8), "stonedark")
        K.add(cylinder((cx, y, 5), R + 3.0, 1.2, 8, radius_top=R + 2.6), "snow", "_Snow")
        # Fût sucre d'orge géant
        striped_tube(K, [(cx, y, 6 + k * 2) for k in range(31)], R, sides=24, stripes=4, twist=0.6)
        for z in (6.6, 36.0, 65.4):
            K.add(torus((cx, y, z), R + 0.15, 0.6, 24, 5), "white", "_Gold")
        # Fenêtres en ogive allumées, devant (ville) et derrière (village)
        for z in (18.0, 46.0):
            for d in (-1, 1):
                wy = y + d * (R - 0.1)
                K.add(box((cx, wy, z), (3.0, 0.8, 5.0), bevel=0.1), "white", "_Glow")
                K.add(sphere((cx, wy, z + 2.5), (1.5, 0.4, 1.4), 10, 4), "white", "_Glow")
                K.add(box((cx, wy + d * 0.25, z - 2.8), (4.2, 1.2, 0.6), bevel=0.1), "white", "_Gold")
                K.add(box((cx, wy + d * 0.3, z - 2.4), (4.0, 1.4, 0.5), bevel=0.15), "snow", "_Snow")
        # Balcon crénelé en pain d'épices
        K.add(cylinder((cx, y, 66), R + 2.0, 2.4, 8), "gingerdark")
        K.add(cylinder((cx, y, 68.4), R + 2.2, 0.5, 8), "icing")
        for j in range(12):
            a = 2 * math.pi * j / 12
            mx, my = cx + math.cos(a) * (R + 1.3), y + math.sin(a) * (R + 1.3)
            K.add(box((mx, my, 70.0), (2.2, 2.2, 2.8), bevel=0.15), ("candywhite", "candyred")[j % 2])
            K.add(ico((mx, my, 71.6), 1.25, 1, 0.15, 90 + j, squash=0.5), "snow", "_Snow")
        for j in range(8):
            a0, a1 = 2 * math.pi * j / 8, 2 * math.pi * (j + 1) / 8
            rr = R + 2.0
            icicles(K, (cx + math.cos(a0) * rr, y + math.sin(a0) * rr, 66.0),
                    (cx + math.cos(a1) * rr, y + math.sin(a1) * rr, 66.0), 4, length=2.6, seed=j + (s > 0) * 9)
        # Sapin décoré sur la tour, avec son étoile
        pine_tree(K, (cx, y, 67.0), 27.0, seed=11 + (s > 0), bulbs=True, ornaments=True, star=True)

    # Le portail est en deux décors (Roblox : 20 000 triangles au plus par pièce) : les tours, puis l'arche
    T, K = K, Kit()
    # Arche de glace, cerclée d'or, neige dessus, glaçons et guirlande dessous
    center = (0, y, spring)
    arch_ring(K, center, inner, inner + 3.6, 7.0, 0, math.pi, 24, "white", "_Ice")
    for d in (-1, 1):
        arch_ring(K, (0, y + d * 3.6, spring), inner + 2.6, inner + 3.9, 0.6, 0, math.pi, 24, "white", "_Gold")
        arch_ring(K, (0, y + d * 3.6, spring), inner - 0.3, inner + 0.5, 0.5, 0, math.pi, 24, "white", "_Gold")
    arch_ring(K, center, inner + 3.5, inner + 4.4, 7.8, math.radians(28), math.radians(152), 16, "snow", "_Snow")
    ring_pts = []
    for i in range(17):
        a = math.pi * i / 16
        ring_pts.append((math.cos(a) * (inner - 0.6), y - 3.9, spring + math.sin(a) * (inner - 0.6)))
    garland(K, ring_pts, 1.6, 0.35, 0, wire=False, r=0.45)
    for i in range(16):
        a0, a1 = math.pi * i / 16, math.pi * (i + 1) / 16
        if 0.15 < a0 < math.pi - 0.3:
            for d in (-2.4, 0.0, 2.4):
                p0 = (math.cos(a0) * inner, y + d, spring + math.sin(a0) * inner - 0.1)
                p1 = (math.cos(a1) * inner, y + d, spring + math.sin(a1) * inner - 0.1)
                icicles(K, p0, p1, 1, length=2.2, seed=i * 5 + int(d))

    # Linteau en pain d'épices entre les tours, glaçage festonné, neige
    top = spring + inner + 3.2
    K.add(box((0, y, top + 4.0), (2 * inner + 2, 7.2, 8.0), bevel=0.3), "ginger")
    K.add(box((0, y, top + 8.3), (2 * inner + 3, 8.0, 0.8), bevel=0.3), "icing")
    K.add(box((0, y, top + 9.0), (2 * inner + 3.4, 8.4, 0.9), bevel=0.4), "snow", "_Snow")
    for i in range(14):
        x = -inner + (i + 0.5) * (2 * inner) / 14
        for d in (-1, 1):
            K.add(sphere((x, y + d * 3.65, top + 7.6), (1.2, 0.3, 0.8), 8, 4), "icing")
            K.add(sphere((x, y + d * 3.7, top + 1.0), 0.45, 6, 4), ("gumred", "gumgreen", "gumyellow", "gumblue")[i % 4])
    for d in (-1, 1):
        K.add(box((0, y + d * 3.7, top + 4.0), (2 * inner - 6, 0.4, 4.2), bevel=0.1), "gingerdark")
        K.add(box((0, y + d * 3.85, top + 4.0), (2 * inner - 7, 0.3, 3.2), bevel=0.1), "candyred")

    # Haltère doré géant posé sur le linteau, avec un gros nœud rouge, et l'étoile au-dessus
    hz = top + 13.5
    K.add(segment((-9.5, y, hz), (9.5, y, hz), 0.9, 12), "white", "_Gold")
    for sx in (-1, 1):
        for k, (rad, w) in enumerate(((4.2, 1.4), (3.4, 1.2))):
            x = sx * (7.0 - k * 1.5)
            K.add(cylinder((x - w / 2, y, hz), rad, w, 20, axis="X"), "coal")
            K.add(cylinder((x - w / 2 - 0.05, y, hz), rad * 0.45, w + 0.1, 12, axis="X"), "white", "_Gold")
        K.add(cylinder((sx * 9.4 - 0.4, y, hz), 1.3, 0.8, 12, axis="X"), "white", "_Gold")
    for sx in (-1, 1):
        bow = torus((0, 0, 0), 1.8, 0.65, 10, 5, axis="Y")
        K.add(move(scale(bow, (1.3, 1, 0.8)), (sx * 2.0, y - 1.2, hz)), "candyred")
        K.add(segment((sx * 0.6, y - 1.3, hz - 0.4), (sx * 2.4, y - 1.3, hz - 4.4), 0.5, 4, 0.3), "candyred")
    K.add(sphere((0, y - 1.3, hz), 1.0, 8, 6), "candyred")
    K.add(box((0, y, top + 10.6), (3.0, 3.0, 2.4), bevel=0.2), "gingerdark")
    star_mesh(K, (0, y, hz + 10.0), 4.6)

    # Couronne suspendue au milieu de l'arche, cloche dorée
    cz = spring + inner - 8.5
    K.add(segment((0, y - 3.0, spring + inner), (0, y - 3.0, cz + 4.2), 0.18, 4), "candyred")
    for j in range(22):
        a = j / 22 * 2 * math.pi
        K.add(ico((math.cos(a) * 3.8, y - 3.0, cz + math.sin(a) * 3.8), 1.1, 1, 0.2, 140 + j),
              ("pinedark", "pine", "pinelight")[j % 3])
    for j in range(11):
        a = j / 11 * 2 * math.pi + 0.15
        K.bulb((math.cos(a) * 3.8, y - 3.9, cz + math.sin(a) * 3.8), j, 0.42)
    K.add(cone((0, y - 3.0, cz - 2.2), 1.9, 3.2, 14), "white", "_Gold")
    K.add(sphere((0, y - 3.0, cz + 1.0), 0.8, 8, 6), "white", "_Gold")
    K.add(sphere((0, y - 3.0, cz - 2.5), 0.55, 8, 6), "white", "_Gold")
    for sx in (-1, 1):
        bow = torus((0, 0, 0), 1.2, 0.45, 8, 4, axis="Y")
        K.add(move(scale(bow, (1.2, 1, 0.75)), (sx * 1.3, y - 3.9, cz - 3.9)), "candyred")

    # Sucres d'orge géants qui encadrent l'ouverture, crosses vers le centre
    for s in (-1, 1):
        pts = cane_points(34.0, 5.0, (s * (inner - 1.6), y - 5.6, 0), yaw=0 if s < 0 else 180)
        pts = pts[:-14:3] + pts[-14:]  # tige : un point par mètre suffit
        striped_tube(K, pts, 2.0, sides=12, stripes=2, twist=1.0)

    K.emit(P, "Season_Gate")
    K = T
    # Bonshommes de neige gardiens qui font les biceps devant chaque tour
    for s in (-1, 1):
        tmp = Kit()
        snowman_mesh(tmp)
        gx, gy = s * (half + 2.0), y - R - 9.0
        for suffix, parts in tmp.parts.items():
            for bm, spec in parts:
                scale(bm, (2.4, 2.4, 2.4))
                K.add(move(bm, (gx, gy, 6.2)), spec, suffix)
        K.add(cylinder((gx, gy, 0), 5.5, 6.2, 10), "stonegrey")
        K.add(cylinder((gx, gy, 6.0), 5.9, 0.6, 10), "snow", "_Snow")

    # Cadeaux géants et congères au pied
    r = random.Random(5)
    for s in (-1, 1):
        for k, (dx, dy, sz) in enumerate(((-1.0, -14.0, 4.2), (3.0, -13.0, 3.0), (1.0, -16.5, 2.4), (5.0, 12.5, 4.6),
                                          (1.5, 14.0, 3.2))):
            w = sz * r.uniform(0.9, 1.2)
            gift_box(K, (s * (inner + 3.0 + dx), y + dy, 0), (w, w * r.uniform(0.85, 1.1), sz),
                     ("giftred", "giftgreen", "giftblue", "giftpurple")[(k + (s > 0)) % 4], yaw=r.uniform(-25, 25))
        for k in range(5):
            a = 2 * math.pi * k / 5 + 0.3
            K.add(ico((s * half + math.cos(a) * (R + 3.5), y + math.sin(a) * (R + 3.5), 0), r.uniform(2.4, 3.4), 1,
                      0.2, 200 + k + (s > 0) * 7, squash=0.4), "snow", "_Snow")
    K.emit(P, "Season_GateTowers")


def build_lane(P):
    """Allée de pavés givrés de la porte à la place, bordures de pierre, congères le long."""
    K = Kit()
    y0, y1, w = LY["gate_y"] + 3, LY["lane_end"], LY["lane_width"]
    n = int((y1 - y0) / 6)
    for i in range(n):
        y = y0 + (i + 0.5) * (y1 - y0) / n
        K.add(box((0, y, 0.08), (w, (y1 - y0) / n + 0.02, 0.16)), "cobbles")
        for s in (-1, 1):
            K.add(box((s * (w / 2 + 0.35), y, 0.2), (0.7, (y1 - y0) / n - 0.15, 0.4), bevel=0.08),
                  ("stonegrey", "stonedark")[(i + (s > 0)) % 2])
    K.emit(P, "Season_Lane")
    K = Kit()
    r = random.Random(77)
    for i in range(int((y1 - y0) / 3)):
        y = y0 + i * 3 + r.uniform(-0.5, 0.5)
        for s in (-1, 1):
            K.add(ico((s * (w / 2 + 2.2 + r.uniform(0, 1.0)), y, 0), r.uniform(1.4, 2.2), 1, 0.2, i * 2 + (s > 0),
                      squash=0.38), "snow", "_Snow")
    K.emit(P, "Season_LaneBanks")


def build_plaza(P):
    """Place ronde pavée : cercles de pavés, muret de neige, et le grand sapin."""
    cx, cy = LY["plaza"]
    R = LY["plaza_r"]
    K = Kit()
    rings = 5
    for i in range(rings):
        r0, r1 = R * i / rings, R * (i + 1) / rings
        segs = 8 + i * 6
        for j in range(segs):
            a0, a1 = 2 * math.pi * j / segs, 2 * math.pi * (j + 1) / segs
            bm = bmesh.new()
            vs = [bm.verts.new((cx + math.cos(a) * r, cy + math.sin(a) * r, z))
                  for a, r, z in ((a0, r0, 0.18), (a1, r0, 0.18), (a1, r1, 0.18), (a0, r1, 0.18))]
            bm.faces.new(vs)
            under = [bm.verts.new((v.co.x, v.co.y, 0.0)) for v in vs]
            bm.faces.new(list(reversed(under)))
            for k in range(4):
                bm.faces.new((vs[k], under[k], under[(k + 1) % 4], vs[(k + 1) % 4]))
            K.add(_finish(bm), "cobbles" if (i + j) % 3 else "cobbledark")
    # Bordure de pierre (ouverte côté allée -Y et vers les bâtiments)
    segs = 40
    for j in range(segs):
        a = 2 * math.pi * (j + 0.5) / segs
        deg = math.degrees(a) % 360
        if any(abs(((deg - g + 180) % 360) - 180) < 12 for g in (270, 180, 0, 90)):
            continue
        bm = box((0, 0, 0), (R * 2 * math.pi / segs - 0.3, 1.0, 0.7), bevel=0.1)
        rotate(bm, math.degrees(a) + 90, "Z")
        K.add(move(bm, (cx + math.cos(a) * (R + 0.5), cy + math.sin(a) * (R + 0.5), 0.35)), "stonegrey")
        sn = box((0, 0, 0), (R * 2 * math.pi / segs - 0.2, 1.1, 0.3), bevel=0.12)
        rotate(sn, math.degrees(a) + 90, "Z")
        K.add(move(sn, (cx + math.cos(a) * (R + 0.5), cy + math.sin(a) * (R + 0.5), 0.8)), "snow", "_Snow")
    K.emit(P, "Season_Plaza")

    # Le grand sapin (30 studs), boules, guirlande en spirale, étoile, cadeaux géants au pied
    K = Kit()
    H = 34.0
    K.add(cylinder((cx, cy, 0.18), 6.5, 1.2, 16, radius_top=6.0), "stonegrey")       # bac de pierre
    K.add(cylinder((cx, cy, 1.38), 6.1, 0.4, 16), "snow", "_Snow")
    k = pine_tree(K, (cx, cy, 1.4), H, 21, snow=True, bulbs=False, ornaments=True, star=True, tiers=9)
    # guirlande en spirale
    pts = []
    turns = 4.5
    for i in range(int(turns * 18) + 1):
        t = i / (turns * 18)
        z = 1.4 + H * (0.16 + 0.8 * t)
        rad = H * (0.36 * (1 - (0.16 + 0.8 * t - 0.14) / 0.78) + 0.06) * 0.95 + 0.3
        a = t * turns * 2 * math.pi
        pts.append((cx + math.cos(a) * rad, cy + math.sin(a) * rad, z))
    for i in range(len(pts) - 1):
        K.add(segment(pts[i], pts[i + 1], 0.12, 4), "ribbongold")
    for i, p in enumerate(pts[::2]):
        K.bulb((p[0], p[1], p[2] - 0.3), i, 0.42)
    for i in range(10):
        a = i / 10 * 2 * math.pi + 0.3
        rr = 8.5 + (i % 2) * 1.5
        s = 2.2 + (i % 3) * 0.7
        gift_box(K, (cx + math.cos(a) * rr, cy + math.sin(a) * rr, 0.18), (s, s * 0.9, s * (0.8 + (i % 2) * 0.4)),
                 ("giftred", "giftblue", "giftgreen", "giftpurple")[i % 4], "ribbongold" if i % 2 else "icing",
                 yaw=i * 33)
    K.emit(P, "Season_GiantTree")


def build_workshop(P):
    """Atelier de Jingles : maison en pain d'épices (façade vers +X, vers la place)."""
    K = Kit()
    w, d, h = 26.0, 20.0, 12.0   # w : le long de la façade, d : profondeur
    door_w, door_h = 7.0, 9.0
    parts_local = []

    def L(bm, spec="ginger", suffix=""):
        parts_local.append((bm, spec, suffix))
        return bm

    # Socle et plancher
    L(box((0, d / 2, 0.4), (w + 1.2, d + 1.2, 0.8), bevel=0.15), "stonegrey")
    # Murs en épais biscuit (façade percée d'une porte et de 2 fenêtres rondes)
    t = 1.0
    side = (w - door_w) / 2
    for s in (-1, 1):
        L(box((s * (door_w / 2 + side / 2), t / 2, h / 2 + 0.8), (side, t, h)), "ginger")
        L(box((s * (w / 2 - t / 2), d / 2, h / 2 + 0.8), (t, d, h)), "ginger")
    L(box((0, t / 2, door_h + 0.8 + (h - door_h) / 2), (door_w, t, h - door_h)), "ginger")
    L(box((0, d - t / 2, h / 2 + 0.8), (w, t, h)), "ginger")
    # Glaçage : bordures, coins, gouttes
    L(box((0, -0.15, h + 0.85), (w + 0.6, 0.6, 0.7), bevel=0.2), "icing")
    for s in (-1, 1):
        L(box((s * (w / 2), -0.1, h / 2 + 0.8), (0.7, 0.7, h), bevel=0.2), "icing")
        L(box((s * (door_w / 2 + 0.3), -0.2, door_h / 2 + 0.8), (0.6, 0.6, door_h), bevel=0.2), "candyred")
    for i in range(14):
        x = -w / 2 + 0.8 + i * (w - 1.6) / 13
        L(sphere((x, -0.4, h + 0.3 - (i % 3) * 0.25), (0.35, 0.2, 0.6 + (i % 3) * 0.25), 6, 4), "icing")
    # Porte arrondie (vantaux en tablette de chocolat) ouverte vers l'intérieur : lueur chaude
    arch = [(-door_w / 2, 0.8), (door_w / 2, 0.8), (door_w / 2, door_h - 1.5)]
    for i in range(1, 8):
        a = math.pi * i / 8
        arch.append((math.cos(a) * door_w / 2, door_h - 1.5 + math.sin(a) * 1.8 + 0.8))
    arch.append((-door_w / 2, door_h - 1.5))
    glow = extrude([(x, z) for x, z in arch], 0.2, y0=d - 1.3)
    L(glow, "white", "_Glow")
    # Fenêtres rondes à croisillons (vitraux éclairés) et jardinières de bonbons
    for s in (-1, 1):
        x = s * (door_w / 2 + side / 2)
        L(cylinder((x, -0.1, 7.2), 2.0, 0.3, 14, axis="Y"), "white", "_Glow")
        L(torus((x, -0.3, 7.2), 2.1, 0.32, 14, 5, axis="Y"), "candyred")
        L(box((x, -0.35, 7.2), (4.0, 0.2, 0.3)), "icing")
        L(box((x, -0.35, 7.2), (0.3, 0.2, 4.0)), "icing")
        L(box((x, -0.8, 4.4), (4.6, 1.2, 0.9), bevel=0.15), "gingerdark")
        for j in range(5):
            L(sphere((x - 1.8 + j * 0.9, -0.8, 5.05), 0.42, 8, 5),
              ("gumred", "gumgreen", "gumyellow", "gumblue", "gumpurple")[(j + (s > 0)) % 5])
        # piliers sucre d'orge aux angles
    # Toit : deux pans en écailles, gros débord, neige épaisse, rive en glaçage festonné
    rise = 9.0
    over = 1.6
    half = w / 2 + over
    sl = math.degrees(math.atan2(rise, half))
    ln = math.hypot(rise, half)
    for s in (-1, 1):
        bm = box((0, 0, 0), (ln, d + over * 2, 0.8))
        rotate(bm, s * sl, "Y")
        L(move(bm, (s * half / 2, d / 2, h + 0.8 + rise / 2 + 0.3)), {"top": "gingertiles", "side": "gingerdark",
                                                                     "bottom": "gingerdark"})
        sn = box((0, 0, 0), (ln * 0.92, d + over * 2 - 0.2, 0.9), bevel=0.35)
        rotate(sn, s * sl, "Y")
        L(move(sn, (s * half / 2 * 0.98, d / 2, h + 0.8 + rise / 2 + 1.05)), "snow", "_Snow")
        for i in range(9):
            yy = -over + i * (d + over * 2) / 8
            L(ico((s * half * 0.96, yy, h + 0.8 + 0.55), 0.7, 1, 0.15, i + (s > 0) * 20, squash=0.6), "snow", "_Snow")
    tri = extrude([(-w / 2, 0), (w / 2, 0), (0, rise)], 0.8, y0=-0.2)
    L(move(tri, (0, 0, h + 0.8)), "ginger")
    L(move(extrude([(-w / 2, 0), (w / 2, 0), (0, rise)], 0.8, y0=d - 0.6), (0, 0, h + 0.8)), "ginger")
    # Rond de fenêtre du pignon : gros biscuit-étoile
    L(cylinder((0, -0.4, h + 4.2), 2.6, 0.4, 16, axis="Y"), "icing")
    L(cylinder((0, -0.65, h + 4.2), 2.2, 0.3, 16, axis="Y"), "white", "_Glow")
    # Cheminée en briques de nougat, neige, fumée (effet client)
    L(box((w * 0.25, d * 0.68, h + rise + 0.8), (3.0, 3.0, 7.0), bevel=0.1), "brick")
    L(box((w * 0.25, d * 0.68, h + rise + 4.4), (3.6, 3.6, 0.8), bevel=0.15), "icing")
    L(ico((w * 0.25, d * 0.68, h + rise + 5.0), 1.6, 1, 0.15, 9, squash=0.5), "snow", "_Snow")
    # Glaçons et guirlandes le long des rives
    for s in (-1, 1):
        icicles_local = []
        for i in range(16):
            yy = -over + 0.5 + i * (d + over * 2 - 1) / 15
            ln_i = 0.6 + ((i * 7) % 5) * 0.25
            bm = cone((0, 0, 0), 0.2, ln_i, 5)
            rotate(bm, 180, "X")
            L(move(bm, (s * (half - 0.2), yy, h + 0.5)), "white", "_Ice")
    # Guirlande en V sur le pignon
    gp = [(-w / 2 - 0.6, -0.9, h + 1.0), (0, -0.9, h + rise + 0.6), (w / 2 + 0.6, -0.9, h + 1.0)]
    gk = Kit()
    garland(gk, gp, 1.1, 0.35, 0, wire=False, r=0.36)
    for suffix, parts in gk.parts.items():
        for bm, spec in parts:
            L(bm, spec, suffix)
    # Sucres d'orge de part et d'autre de la porte, enseigne (marteau doré)
    ck = Kit()
    for s in (-1, 1):
        candy_cane(ck, (s * (door_w / 2 + 1.4), -1.4, 0.8), 6.5, 0.38, yaw=0 if s > 0 else 180)
    for suffix, parts in ck.parts.items():
        for bm, spec in parts:
            L(bm, spec, suffix)
    L(box((0, -0.6, door_h + 2.0), (5.0, 0.4, 1.8), bevel=0.2), "candyred")
    L(box((0, -0.85, door_h + 2.0), (2.4, 0.2, 0.5)), "white", "_Gold")
    L(box((-1.0, -0.85, door_h + 2.0), (0.7, 0.2, 1.2)), "white", "_Gold")
    # Intérieur visible : établi et tapis de cadeaux
    L(box((-6, d - 3.5, 2.6), (8, 2.6, 0.5)), "wooddark")
    for s in (-1, 1):
        L(box((-6 + s * 3.5, d - 3.5, 1.7), (0.5, 2.2, 1.8)), "wooddark")
    L(box((5, d - 3.5, 2.0), (10, 2.4, 0.4)), "rubber")
    gk2 = Kit()
    for j in range(4):
        gift_box(gk2, (1.5 + j * 2.4, d - 3.5, 2.2), (1.4, 1.4, 1.2), ("giftred", "giftblue", "giftgreen",
                                                                       "giftpurple")[j], yaw=j * 20)
    for suffix, parts in gk2.parts.items():
        for bm, spec in parts:
            L(bm, spec, suffix)
    # Pose : façade (-Y local) vers +X monde (la place), au centre de l'atelier
    wx, wy = LY["workshop"]
    for bm, spec, suffix in parts_local:
        move(bm, (0, -d / 2, 0))
        rotate(bm, 90, "Z")  # -Y local -> +X
        move(bm, (wx, wy, 0))
        K.add(bm, spec, suffix)
    K.emit(P, "Season_Workshop")


def build_stable(P):
    """Écurie de Rudolph : grange rouge à bardage, portes en X, grenier à foin (façade vers -X, vers la place)."""
    K = Kit()
    w, d, h = 28.0, 22.0, 13.0
    door_w, door_h = 10.0, 10.0
    parts_local = []

    def L(bm, spec, suffix=""):
        parts_local.append((bm, spec, suffix))

    L(box((0, d / 2, 0.5), (w + 1.4, d + 1.4, 1.0), bevel=0.15), "stonedark")
    t = 0.8
    side = (w - door_w) / 2
    for s in (-1, 1):
        L(box((s * (door_w / 2 + side / 2), t / 2, h / 2 + 1), (side, t, h)), {"front": "barnplanks", "side": "barnred"})
        L(box((s * (w / 2 - t / 2), d / 2, h / 2 + 1), (t, d, h)), {"left": "barnplanks", "right": "barnplanks",
                                                                     "side": "barnred"})
        # Poteaux d'angle blancs
        L(box((s * (w / 2), -0.1, h / 2 + 1), (0.9, 0.9, h)), "barnwhite")
        L(box((s * (door_w / 2 + 0.3), -0.15, h / 2 + 1), (0.7, 0.7, h)), "barnwhite")
        # Battant ouvert (en X blanc)
        lx = s * (door_w / 2 + 2.7)
        L(box((lx, -0.8, door_h / 2 + 1), (5.0, 0.4, door_h)), "barnred")
        L(box((lx, -1.05, door_h / 2 + 1), (5.0, 0.2, 0.6)), "barnwhite")
        L(box((lx, -1.05, 1.3), (5.0, 0.2, 0.6)), "barnwhite")
        L(box((lx, -1.05, door_h + 0.7), (5.0, 0.2, 0.6)), "barnwhite")
        for sign in (-1, 1):
            bm = box((0, 0, 0), (0.5, 0.2, math.hypot(5.0, door_h) - 0.8))
            rotate(bm, sign * math.degrees(math.atan2(5.0, door_h)), "Y")
            L(move(bm, (lx, -1.05, door_h / 2 + 1)), "barnwhite")
    L(box((0, t / 2, door_h + 1 + (h - door_h) / 2), (door_w, t, h - door_h)), "barnred")
    L(box((0, d - t / 2, h / 2 + 1), (w, t, h)), "barnplanks")
    L(box((0, d - 1.2, door_h / 2 + 1), (door_w, 0.2, door_h)), "white", "_Glow")
    # Toit à la Mansart (deux pentes par côté), ardoise, neige
    lower_rise, upper_rise = 5.0, 4.0
    inset = 3.2
    for s in (-1, 1):
        # pente basse
        x0, z0 = s * (w / 2 + 1.0), h + 1
        x1, z1 = s * (w / 2 - inset), h + 1 + lower_rise
        ln = math.hypot(x1 - x0, z1 - z0)
        ang = math.degrees(math.atan2(z1 - z0, abs(x1 - x0)))
        bm = box((0, 0, 0), (ln, d + 2.0, 0.6))
        rotate(bm, s * ang, "Y")
        L(move(bm, ((x0 + x1) / 2, d / 2, (z0 + z1) / 2 + 0.2)), "roofslate")
        sn = box((0, 0, 0), (ln * 0.9, d + 1.8, 0.7), bevel=0.3)
        rotate(sn, s * ang, "Y")
        L(move(sn, ((x0 + x1) / 2, d / 2, (z0 + z1) / 2 + 0.75)), "snow", "_Snow")
        # pente haute
        x2, z2 = 0, h + 1 + lower_rise + upper_rise
        ln2 = math.hypot(x2 - x1, z2 - z1)
        ang2 = math.degrees(math.atan2(z2 - z1, abs(x2 - x1)))
        bm = box((0, 0, 0), (ln2 + 0.3, d + 2.0, 0.6))
        rotate(bm, s * ang2, "Y")
        L(move(bm, ((x1 + x2) / 2, d / 2, (z1 + z2) / 2 + 0.2)), "roofslate")
        sn = box((0, 0, 0), (ln2 * 0.95, d + 1.8, 0.8), bevel=0.35)
        rotate(sn, s * ang2, "Y")
        L(move(sn, ((x1 + x2) / 2, d / 2, (z1 + z2) / 2 + 0.8)), "snow", "_Snow")
        for i in range(15):
            yy = -0.8 + i * (d + 1.6) / 14
            ln_i = 0.7 + ((i * 5) % 4) * 0.3
            bm = cone((0, 0, 0), 0.2, ln_i, 5)
            rotate(bm, 180, "X")
            L(move(bm, (x0, yy, z0 - 0.1)), "white", "_Ice")
    prof = [(-w / 2, 0), (w / 2, 0), (w / 2 - inset, lower_rise), (0, lower_rise + upper_rise),
            (-w / 2 + inset, lower_rise)]
    L(move(extrude(prof, 0.8, y0=-0.1), (0, 0, h + 1)), "barnred")
    L(move(extrude(prof, 0.8, y0=d - 0.7), (0, 0, h + 1)), "barnred")
    # Porte du grenier (foin qui dépasse), poulie
    L(box((0, -0.3, h + 4.4), (4.2, 0.3, 4.0)), "wooddark")
    L(box((0, -0.5, h + 4.4), (3.4, 0.2, 3.2)), "white", "_Glow")
    for j in range(6):
        L(ico((-1.4 + j * 0.55, -0.9, h + 2.8), 0.6, 1, 0.3, j + 70, squash=0.5), "hay")
    L(box((0, -2.0, h + 8.2), (0.5, 4.0, 0.5)), "wooddark")
    # Couronne géante au-dessus de la porte
    for j in range(18):
        a = j / 18 * 2 * math.pi
        L(ico((math.cos(a) * 2.2, -0.9, h - 1.0 + math.sin(a) * 2.2), 0.8, 1, 0.2, 90 + j), ("pinedark", "pine")[j % 2])
    for j in range(6):
        a = j / 6 * 2 * math.pi + 0.3
        L(sphere((math.cos(a) * 2.2, -1.5, h - 1.0 + math.sin(a) * 2.2), 0.35, 6, 4), "gumred")
    L(sphere((0, -1.6, h - 3.2), 0.55, 6, 4), "candyred")
    # Foin, mangeoire et haltère en rondins devant et dedans
    for j, (x, y) in enumerate(((-8, d - 4), (-5, d - 3), (8, d - 4), (-11, -3.5), (11.5, -3.0))):
        L(box((x, y, 2.0), (3.2, 2.4, 2.0), bevel=0.2), {"top": "hay", "side": "haydark"})
    L(box((0, d - 2.2, 1.9), (9, 1.8, 1.4), bevel=0.1), "wooddark")
    L(cylinder((5.5, 6, 2.0), 0.3, 7, 8, axis="X"), "trunk")
    for s in (-1, 1):
        L(cylinder((5.5 + s * 3.3 - 0.4, 6, 2.0), 1.3, 0.8, 10, axis="X"), "trunk")
    # Guirlande le long de la façade sous l'avant-toit
    gk = Kit()
    garland(gk, [(-w / 2 - 0.5, -1.2, h + 0.7), (-w / 4, -1.2, h + 0.7), (0, -1.2, h + 0.7), (w / 4, -1.2, h + 0.7),
                 (w / 2 + 0.5, -1.2, h + 0.7)], 1.1, 0.6, 1, wire=False, r=0.36)
    for suffix, parts in gk.parts.items():
        for bm, spec in parts:
            L(bm, spec, suffix)
    sx, sy = LY["stable"]
    for bm, spec, suffix in parts_local:
        move(bm, (0, -d / 2, 0))
        rotate(bm, -90, "Z")  # -Y local -> -X monde
        move(bm, (sx, sy, 0))
        K.add(bm, spec, suffix)
    K.emit(P, "Season_Stable")


def build_stages(P):
    """Estrades des boss : Jingles sur un cadeau géant, Rudolph sur une souche, Santa sur un trône de cadeaux."""
    top = LY["stage_top"]
    # Jingles : paquet géant (le dessus est l'estrade), marches de glaçage
    K = Kit()
    x, y = LY["elf_stage"]
    K.add(box((x, y, top / 2), (12, 12, top), bevel=0.15), "giftred")
    K.add(box((x, y, top / 2), (12.1, 2.0, top + 0.1)), "ribbongold")
    K.add(box((x, y, top / 2), (2.0, 12.1, top + 0.1)), "ribbongold")
    for s in (-1, 1):
        K.add(box((x + 7.0, y + s * 3, 0.55), (2.0, 3.6, 1.1), bevel=0.15), "icing")
        candy_cane(K, (x + 5.6, y + s * 5.6, top), 5.5, 0.34, yaw=90 * s)
        candy_cane(K, (x - 5.6, y + s * 5.6, top), 5.5, 0.34, yaw=90 * s)
    K.add(box((x - 5.2, y, top + 3.0), (1.6, 10, 6.0), bevel=0.2), "gingerdark")  # dossier : tableau de l'atelier
    K.add(box((x - 4.3, y, top + 3.0), (0.2, 9, 5.0)), "candywhite")
    garland(K, [(x - 4.1, y - 4.5, top + 5.6), (x - 4.1, y, top + 6.2), (x - 4.1, y + 4.5, top + 5.6)], 0.9, 0.4, 2,
            wire=False, r=0.3)
    K.emit(P, "Season_ElfStage")
    # Rudolph : souche géante, foin, lanternes
    K = Kit()
    x, y = LY["reindeer_stage"]
    K.add(cylinder((x, y, 0), 6.6, top, 18, radius_top=6.2), "trunk")
    for i in range(4):
        K.add(torus((x, y, top + 0.02), 1.4 + i * 1.3, 0.12, 18, 3), "woodwarm")
    for j in range(6):
        a = j / 6 * 2 * math.pi
        root = segment((x + math.cos(a) * 5.8, y + math.sin(a) * 5.8, 1.2),
                       (x + math.cos(a) * 8.2, y + math.sin(a) * 8.2, 0.1), 0.9, 6, 0.4)
        K.add(root, "trunk")
    K.add(ico((x, y + 6.0, 0.2), 2.0, 1, 0.2, 13, squash=0.45), "snow", "_Snow")
    for s in (-1, 1):
        K.add(box((x + s * 2.5, y + 7.5, 1.0), (3.0, 2.2, 2.0), bevel=0.2), {"top": "hay", "side": "haydark"})
    K.emit(P, "Season_ReindeerStage")
    # Swole Santa : trône sur une montagne de cadeaux, au bord de la patinoire
    K = Kit()
    x, y = LY["santa_stage"]
    K.add(box((x, y, top / 2), (14, 12, top), bevel=0.2), "candywhite")
    K.add(box((x, y, top + 0.05), (13.2, 11.2, 0.1)), "santared")
    for i in range(4):
        K.add(box((x, y - 6.6 - i * 0.6, top * (3 - i) / 4 / 2 + 0.01), (6, 0.8, top * (4 - i) / 4)), "santared")
    # trône : dossier en sucre d'orge et coussins de velours
    K.add(box((x, y + 4.4, top + 1.2), (6, 3, 2.4), bevel=0.3), "santared")
    K.add(box((x, y + 5.6, top + 4.5), (6.6, 1.0, 7.0), bevel=0.3), "santared")
    K.add(box((x, y + 5.2, top + 4.5), (5.6, 0.3, 6.0), bevel=0.2), "fur")
    for s in (-1, 1):
        striped_tube(K, [(x + s * 3.6, y + 5.0, top + k * 0.3) for k in range(31)], 0.55, sides=10)
        K.add(sphere((x + s * 3.6, y + 5.0, top + 9.4), 0.9, 8, 6), "white", "_Gold")
    star_mesh(K, (x, y + 5.6, top + 9.6), 1.6)
    for i in range(8):
        a = i / 8 * math.pi + math.pi
        s = 1.6 + (i % 3) * 0.6
        gift_box(K, (x + math.cos(a) * 8.5, y + 3 + math.sin(a) * -2.0 + 4, 0), (s, s, s * 1.1),
                 ("giftred", "giftblue", "giftgreen", "giftpurple")[i % 4], yaw=i * 23)
    K.emit(P, "Season_SantaStage")


def build_rink(P):
    """Patinoire de Swole Santa : glace, palissade rouge et blanche, mâts lumineux, gradins de neige."""
    cx, cy = LY["rink"]
    R = LY["rink_r"]
    K = Kit()
    K.add(cylinder((cx, cy, 0.0), R, 0.3, 40), "white", "_Ice")
    K.emit(P, "Season_RinkIce")
    K = Kit()
    n = 44
    gap = 9  # entrée face au trône de Santa (-Y)
    for j in range(n):
        a0 = 2 * math.pi * j / n
        a1 = 2 * math.pi * (j + 1) / n
        mid = (a0 + a1) / 2
        if abs(((math.degrees(mid) - 270 + 180) % 360) - 180) < gap:
            continue
        L = 2 * (R + 0.4) * math.sin(math.pi / n)
        bm = box((0, 0, 0), (L + 0.05, 0.5, 2.2))
        rotate(bm, math.degrees(mid) + 90, "Z")
        K.add(move(bm, (cx + math.cos(mid) * (R + 0.4), cy + math.sin(mid) * (R + 0.4), 1.1)),
              "rinkboard" if j % 2 else "rinkboardw")
        cap = box((0, 0, 0), (L + 0.1, 0.8, 0.2), bevel=0.05)
        rotate(cap, math.degrees(mid) + 90, "Z")
        K.add(move(cap, (cx + math.cos(mid) * (R + 0.4), cy + math.sin(mid) * (R + 0.4), 2.25)), "woodwarm")
        if j % 4 == 0:
            p = (cx + math.cos(a0) * (R + 1.2), cy + math.sin(a0) * (R + 1.2))
            K.add(cylinder((p[0], p[1], 0), 0.25, 9.0, 6), "lanternmetal")
            K.add(sphere((p[0], p[1], 9.2), 0.6, 8, 6), "white", "_Glow")
            K.add(ico((p[0], p[1], 9.8), 0.5, 1, 0.1, j, squash=0.5), "snow", "_Snow")
    # guirlandes entre les mâts (au-dessus de la palissade)
    posts = []
    for j in range(0, n, 4):
        a0 = 2 * math.pi * j / n
        if abs(((math.degrees(a0) - 270 + 180) % 360) - 180) < gap + 6:
            continue
        posts.append((cx + math.cos(a0) * (R + 1.2), cy + math.sin(a0) * (R + 1.2), 8.6))
    for i in range(len(posts) - 1):
        garland(K, [posts[i], posts[i + 1]], 1.5, 1.2, i * 3, wire=True, r=0.34)
    # Gradins de neige en arc (au fond, côté +Y)
    for i in range(3):
        r0 = R + 4 + i * 3.4
        for j in range(14):
            a0 = math.radians(20 + j * 10)
            a1 = math.radians(20 + (j + 1) * 10)
            mid = (a0 + a1) / 2
            L = 2 * r0 * math.sin(math.radians(5))
            bm = box((0, 0, 0), (L + 0.2, 3.2, 1.2 + i * 1.3), bevel=0.3)
            rotate(bm, math.degrees(mid) + 90, "Z")
            K.add(move(bm, (cx + math.cos(mid) * (r0 + 1.6), cy + math.sin(mid) * (r0 + 1.6), (1.2 + i * 1.3) / 2)),
                  "snow", "_Snow")
    K.emit(P, "Season_Rink")
    # Sapin du centre de la patinoire (posé sur la glace)
    K = Kit()
    pine_tree(K, (cx, cy, 0.3), 20, 31, snow=True, ornaments=True, star=True, tiers=7)
    K.add(cylinder((cx, cy, 0.3), 3.2, 0.9, 14), "snow", "_Snow")
    K.emit(P, "Season_RinkTree")


def build_sleigh(P):
    """Le traîneau de Santa (rouge et or, patins en volute, sac de cadeaux) : décor et objet de la finale."""
    K = Kit()
    L, W = 11.0, 5.0
    # caisse : profil en volute
    prof = [(-L / 2, 1.2), (L / 2 - 1.0, 1.2), (L / 2, 2.2), (L / 2 - 0.4, 4.6), (L / 2 + 0.8, 5.6), (L / 2 + 0.3, 6.2),
            (L / 2 - 1.2, 5.0), (L / 2 - 1.6, 3.6), (-L / 2 + 1.6, 3.6), (-L / 2 + 0.6, 5.4), (-L / 2 - 0.2, 5.2),
            (-L / 2, 3.0)]
    for s in (-1, 1):
        side = extrude([(z_y[0], z_y[1]) for z_y in prof], 0.4, y0=s * W / 2 - (0.4 if s > 0 else 0), axis="Y")
        rotate(side, 90, "Z")
        K.add(side, "santared")
        # liseré doré qui suit le contour du flanc (profil : x le long du traîneau -> Y monde)
        for i in range(len(prof)):
            a, b = prof[i], prof[(i + 1) % len(prof)]
            if a[1] < 1.5 and b[1] < 1.5:
                continue
            K.add(segment((s * (W / 2 + 0.12), a[0], a[1]), (s * (W / 2 + 0.12), b[0], b[1]), 0.14, 5), "white",
                  "_Gold")
    K.add(box((0, 0, 1.4), (W, L, 0.4)), "santared")
    K.add(box((0, -L / 2 + 0.3, 2.4), (W, 0.4, 2.4)), "santared")
    K.add(box((0, L / 2 - 1.2, 2.6), (W - 0.6, 2.2, 1.2), bevel=0.3), "fur")       # banquette
    K.add(box((0, L / 2 - 0.4, 4.0), (W - 0.6, 0.6, 3.0), bevel=0.3), "fur")
    # patins en volute (dorés)
    for s in (-1, 1):
        # le patin court de l'arrière (+Y) vers l'avant (-Y), où il remonte en volute
        pts = [(s * (W / 2 - 0.4), L / 2 + 0.5, 0.25)]
        for k in range(1, 12):
            pts.append((s * (W / 2 - 0.4), L / 2 - (L + 1) * k / 11, 0.25))
        for k in range(1, 9):
            a = math.pi * k / 8
            pts.append((s * (W / 2 - 0.4), -L / 2 - 0.5 - math.sin(a) * 1.4, 0.25 + (1 - math.cos(a)) * 1.4))
        for i in range(len(pts) - 1):
            K.add(segment(pts[i], pts[i + 1], 0.2, 6), "white", "_Gold")
        for yy in (-L / 3, L / 3):
            K.add(segment((s * (W / 2 - 0.4), yy, 0.3), (s * (W / 2 - 0.6), yy, 1.3), 0.15, 5), "white", "_Gold")
    # sac de cadeaux qui déborde
    K.add(ico((0, -1.0, 3.6), 2.2, 2, 0.12, 4, squash=1.1), "cardboard")
    K.add(segment((0, -1.0, 5.6), (0, -1.0, 6.4), 0.5, 6, 0.3), "cardboard")
    K.add(torus((0, -1.0, 5.6), 0.55, 0.14, 8, 4), "ribbongold")
    for i, (x, y, z) in enumerate(((1.2, -2.6, 4.6), (-1.3, -2.2, 5.0), (0.4, 0.6, 5.6))):
        gift_box(K, (x, y, z), (1.2, 1.2, 1.0), ("giftred", "giftblue", "giftgreen")[i], yaw=i * 30)
    # clochettes dorées à l'avant
    for s in (-1, 1):
        K.add(cone((s * 1.2, -L / 2 - 0.1, 4.0), 0.45, 0.8, 8), "white", "_Gold")
    K.emit(P, "Season_Sleigh")


def build_season(P):
    build_small(P)
    build_gate(P)
    build_lane(P)
    build_plaza(P)
    build_workshop(P)
    build_stable(P)
    build_stages(P)
    build_rink(P)
    build_sleigh(P)
