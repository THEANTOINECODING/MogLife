"""
Zone de saison de Noël : SWOLE POLE (D140, design/02_MECANIQUES/SAISONS.md).
Chargé par tools/build_map.py (exec dans son espace de noms : P, W, Frame, decor, bus_stop, landmark… y sont
définis). Une saison = un fichier dans tools/seasons/ : pour passer à Pâques, on remplace ce fichier (mêmes noms de
fonctions : season_zone, season_house), l'emplacement, le mur et la porte restent.

- season_zone()      : le village (dossier world/Map/Season/), au coin nord-est, à l'opposé du Colisée.
- season_house(...)  : la décoration de Noël d'une maison (dossier XmasDeco de chaque parcelle). Le serveur
                       (SeasonService) la range hors du monde et ne la remet que chez les joueurs qui l'ont gagnée et
                       allumée.
Tout est en blocs Roblox (aucun modèle à importer) ; pièces décoratives sans collision, sauf les murs et le sol.
Les ampoules (tag XmasBulb) clignotent côté client (SeasonController).
"""
import math
import random

SEASON_CENTER = (330.0, 330.0)
SEASON_YAW = 45.0          # le -Z local regarde vers la ville (sud-ouest)
SEASON_WALL = 150.0        # rayon du Mur des Colosses autour du village
SEASON_GATE_GAP = 20       # ouverture de la haie au coin nord-est
SNOW = (244, 248, 255)
SNOW_SHADE = (210, 225, 240)
ICE = (190, 225, 250)
PINE = (40, 110, 70)
PINE_DARK = (30, 86, 56)
CANDY_RED = (215, 35, 45)
GINGER = (176, 104, 52)
GINGER_DARK = (120, 66, 32)
ICING = (255, 252, 246)
GOLD_STAR = (255, 214, 70)
BULB_COLORS = ((255, 70, 70), (80, 230, 110), (255, 210, 60), (90, 170, 255))
NO_QUERY = {"CanQuery": False, "CanTouch": False, "CastShadow": False}


def deco(F, name, local, size, color, material="SmoothPlastic", **kw):
    """Pièce décorative : sans collision, invisible aux rayons."""
    extra = dict(NO_QUERY)
    extra.update(kw.pop("extra", {}))
    return P(F, name, local, size, color, material, collide=False, extra=extra, **kw)


def ball(F, name, local, d, color, material="SmoothPlastic", **kw):
    return deco(F, name, local, (d, d, d), color, material, shape="Ball", **kw)


def disc(F, name, local, d, h, color, material="SmoothPlastic", collide=False, **kw):
    """Cylindre debout (axe vertical)."""
    if collide:
        return P(F, name, local, (h, d, d), color, material, roll=90, shape="Cylinder", **kw)
    return deco(F, name, local, (h, d, d), color, material, roll=90, shape="Cylinder", **kw)


def bulb(F, name, local, k, d=0.5):
    """Ampoule de guirlande : néon, couleur de départ selon k (le client la fait clignoter)."""
    return ball(F, name, local, d, BULB_COLORS[k % 4], "Neon", tags=["XmasBulb"], attributes={"Phase": k % 4})


# ------------------------------------------------------------------ petits décors
def xtree(F, name, local, height=8.0, bulbs=True, star=True, k0=0):
    """Sapin de Noël en étages, neige sur chaque étage, ampoules au bord, étoile."""
    x, y, z = local
    c = [disc(F, name + "Trunk", (x, y + height * 0.08, z), height * 0.12, height * 0.16, (110, 70, 40), "Wood")]
    tiers = 4
    for i in range(tiers):
        t = i / tiers
        d = height * (0.78 - 0.17 * i)
        h = height * 0.26
        ty = y + height * (0.16 + 0.2 * i) + h / 2
        c.append(disc(F, f"{name}Tier{i}", (x, ty, z), d, h, PINE if i % 2 == 0 else PINE_DARK, "SmoothPlastic"))
        c.append(disc(F, f"{name}Snow{i}", (x, ty + h / 2 + 0.05, z), d * 0.62, 0.2, SNOW, "Snow"))
        if bulbs:
            n = max(5, int(d * 1.3))
            for j in range(n):
                a = (j / n + i * 0.13) * 2 * math.pi
                r = d / 2 + 0.05
                c.append(bulb(F, f"{name}Bulb{i}_{j}", (x + math.cos(a) * r, ty - h * 0.3, z + math.sin(a) * r),
                              k0 + i + j, d=max(0.35, height * 0.045)))
    if star:
        top = y + height * (0.16 + 0.2 * tiers) + height * 0.06
        c.append(ball(F, name + "Star", (x, top, z), height * 0.12, GOLD_STAR, "Neon",
                      children=[light((255, 220, 120), 1.0, height * 1.5)]))
        for j in range(4):
            c.append(deco(F, f"{name}Ray{j}", (x, top, z), (height * 0.22, height * 0.035, height * 0.035), GOLD_STAR,
                          "Neon", yaw=j * 45, roll=j * 90 % 180))
    return c


def pine(F, name, local, height, k=0):
    """Sapin enneigé de la forêt (sans guirlande)."""
    return xtree(F, name, local, height, bulbs=False, star=False, k0=k)


def candy_cane(F, name, local, height=3.0, yaw=0):
    """Sucre d'orge planté : tige à rayures rouges et blanches, crosse en haut."""
    G = F.child(local, yaw)
    c = []
    n = 6
    seg = height / n
    r = max(0.25, height * 0.07)
    for i in range(n):
        c.append(disc(G, f"{name}Seg{i}", (0, seg * (i + 0.5), 0), r * 2, seg + 0.02, CANDY_RED if i % 2 else ICING))
    hook = r * 3
    c.append(ball(G, name + "Bend", (0, height, 0), r * 2, ICING))
    c.append(deco(G, name + "Hook", (hook / 2, height + r * 0.2, 0), (hook, r * 2, r * 2), CANDY_RED, shape="Cylinder"))
    c.append(ball(G, name + "Bend2", (hook, height + r * 0.2, 0), r * 2, ICING))
    c.append(disc(G, name + "Tip", (hook, height - r * 1.2, 0), r * 2, r * 2.6, CANDY_RED))
    return c


def gift(F, name, local, size, color, ribbon=(255, 214, 70), yaw=0):
    """Paquet cadeau : boîte, deux rubans, nœud."""
    G = F.child(local, yaw)
    w, h, d = size
    return [
        deco(G, name, (0, h / 2, 0), size, color),
        deco(G, name + "RibbonX", (0, h / 2, 0), (w + 0.04, h + 0.04, d * 0.16), ribbon),
        deco(G, name + "RibbonZ", (0, h / 2, 0), (w * 0.16, h + 0.04, d + 0.04), ribbon),
        ball(G, name + "Bow", (0, h + min(w, d) * 0.12, 0), min(w, d) * 0.3, ribbon),
    ]


def snowman(F, name, local, yaw=0, s=1.0):
    """Bonhomme de neige bodybuildé : pectoraux, biceps en double flex, bandeau de sport, écharpe."""
    G = F.child(local, yaw)
    c = [
        P(G, name + "Base", (0, 1.5 * s, 0), (3.2 * s,) * 3, SNOW, "Snow", shape="Ball"),
        ball(G, name + "Torso", (0, 3.9 * s, 0), 2.9 * s, SNOW, "Snow"),
        ball(G, name + "Head", (0, 6.2 * s, 0), 1.6 * s, SNOW, "Snow"),
        disc(G, name + "Scarf", (0, 5.45 * s, 0), 1.9 * s, 0.45 * s, CANDY_RED, "Fabric"),
        deco(G, name + "ScarfTail", (0.5 * s, 4.9 * s, -1.05 * s), (0.5 * s, 1.2 * s, 0.2 * s), CANDY_RED, "Fabric",
             roll=-12),
        disc(G, name + "Band", (0, 6.65 * s, 0), 1.55 * s, 0.32 * s, (60, 120, 230), "Fabric"),
        deco(G, name + "Nose", (0, 6.15 * s, -1.05 * s), (0.25 * s, 0.25 * s, 0.9 * s), (255, 140, 30)),
    ]
    for sx in (-1, 1):
        c.append(ball(G, f"{name}Pec{sx}", (sx * 0.62 * s, 4.45 * s, -1.0 * s), 1.45 * s, SNOW, "Snow"))
        c.append(ball(G, f"{name}Eye{sx}", (sx * 0.3 * s, 6.4 * s, -0.72 * s), 0.2 * s, (30, 30, 34)))
        c.append(ball(G, f"{name}Shoulder{sx}", (sx * 1.6 * s, 4.75 * s, 0), 1.3 * s, SNOW, "Snow"))
        c.append(ball(G, f"{name}Bicep{sx}", (sx * 2.3 * s, 5.35 * s, 0), 1.25 * s, SNOW, "Snow"))
        c.append(deco(G, f"{name}Arm{sx}", (sx * 2.45 * s, 6.3 * s, 0), (0.22 * s, 1.5 * s, 0.22 * s), (110, 70, 40),
                      "Wood"))
        c.append(ball(G, f"{name}Mitt{sx}", (sx * 2.45 * s, 7.1 * s, 0), 0.6 * s, CANDY_RED, "Fabric"))
        c.append(ball(G, f"{name}Button{sx}", (0, (3.4 + sx * 0.45) * s, -1.42 * s), 0.28 * s, (30, 30, 34)))
    return c


def lantern(F, name, local, height=7.0):
    """Lanterne de Noël sur pied (s'allume la nuit : tag StreetLight)."""
    x, y, z = local
    return [
        P(F, name + "Post", (x, y + height / 2, z), (height, 0.45, 0.45), (40, 70, 50), "Metal", roll=90,
          shape="Cylinder"),
        deco(F, name + "Cap", (x, y + height + 0.9, z), (1.5, 0.3, 1.5), (40, 70, 50), "Metal"),
        deco(F, name + "Glow", (x, y + height + 0.25, z), (1.1, 1.1, 1.1), (255, 220, 150), "Neon",
             tags=["StreetLight"], children=[light((255, 205, 140), 1.2, 22)]),
        ball(F, name + "Holly", (x, y + height - 0.55, z), 0.45, CANDY_RED),
    ]


# ------------------------------------------------------------------ la maison de Noël (récompense de Jingles)
def season_house(F, G, H, index):
    """Décoration de Noël d'une parcelle. F : parcelle, G : garage, H : maison (repères de tools/build_map.py)."""
    c = []
    # Neige sur les deux pentes du toit (pignon : faîte au milieu à 20,05, gouttières à ±14,2 / 12,0, z -1,2 → 33,2)
    slope = math.degrees(math.atan2(8.05, 14.2))
    width = math.hypot(14.2, 8.05) + 0.4
    for sx in (-1, 1):
        c.append(deco(H, f"RoofSnow{sx}", (sx * 7.1, 16.32, 16), (width, 0.5, 34.8), SNOW, "Snow", roll=-sx * slope))
        # Glaçons sous la gouttière
        for k in range(14):
            length = 0.6 + ((k * 7 + index) % 4) * 0.25
            c.append(deco(H, f"Icicle{sx}_{k}", (sx * 14.35, 11.7 - length / 2, -0.4 + k * 2.5),
                          (0.22, length, 0.22), (215, 240, 255), "Ice", transparency=0.15))
        # Guirlande le long de la gouttière : fil et ampoules
        c.append(deco(H, f"EaveWire{sx}", (sx * 14.45, 11.85, 16), (0.1, 0.1, 34.2), (30, 70, 40)))
        for k in range(18):
            c.append(bulb(H, f"EaveBulb{sx}_{k}", (sx * 14.45, 11.62, -1.0 + k * 2.0), k + (sx > 0)))
        # Guirlande sur le bord du pignon de la façade, de la gouttière au faîte
        for k in range(1, 8):
            t = k / 8
            c.append(bulb(H, f"GableBulb{sx}_{k}", (sx * 14.2 * (1 - t), 12.0 + 8.05 * t + 0.3, -1.45), k + 2))
    c.append(bulb(H, "RidgeBulb", (0, 20.45, -1.45), 0, d=0.65))
    # Couronnes de houx sur les deux fenêtres de la façade
    for k, wx in enumerate((-8, 8)):
        for j in range(10):
            a = j / 10 * 2 * math.pi
            c.append(ball(H, f"Wreath{k}_{j}", (wx + math.cos(a) * 1.0, 7.4 + math.sin(a) * 1.0, -0.45), 0.62,
                          PINE if j % 2 else PINE_DARK))
        c.append(ball(H, f"WreathBow{k}", (wx, 6.35, -0.55), 0.55, CANDY_RED))
        c.append(ball(H, f"WreathBerry{k}", (wx + 0.7, 7.9, -0.6), 0.3, CANDY_RED))
        # Neige dans les jardinières
        c.append(deco(H, f"WindowSnow{k}", (wx, 4.12, -0.75), (5.3, 0.3, 0.9), SNOW, "Snow"))
    # Neige sur le toit du garage (pente plus douce : faîte 16,05, gouttières 12,15 à ±14)
    gslope = math.degrees(math.atan2(3.9, 14))
    gwidth = math.hypot(14, 3.9) + 0.3
    for sx in (-1, 1):
        c.append(deco(G, f"GarageSnow{sx}", (sx * 7, 14.42, 15), (gwidth, 0.5, 32.4), SNOW, "Snow",
                      roll=-sx * gslope))
        for k in range(15):
            c.append(bulb(G, f"GarageBulb{sx}_{k}", (sx * 14.2, 11.85, 0.2 + k * 2.1), k + 1))
    # Jardin de devant : sapin décoré et ses cadeaux, bonhomme de neige musclé, sucres d'orge le long du chemin
    c += xtree(F, "YardTree", (7.3, 0.1, 9.8), height=8.5, k0=index)
    c += gift(F, "YardGift0", (5.6, 0.1, 8.2), (1.3, 1.1, 1.3), (60, 120, 230), yaw=15)
    c += gift(F, "YardGift1", (8.9, 0.1, 8.0), (1.1, 0.9, 1.1), CANDY_RED, ribbon=ICING, yaw=-20)
    c += gift(F, "YardGift2", (7.4, 0.1, 7.4), (0.9, 1.4, 0.9), (80, 190, 100), yaw=40)
    c += snowman(F, "YardSnowman", (-25.6, 0.1, 5.6), yaw=10, s=0.85)
    for k, (x, z) in enumerate(((11.6, 2.4), (16.4, 2.4), (11.6, 8.4), (16.4, 8.4))):
        c += candy_cane(F, f"PathCane{k}", (x, 0.1, z), height=2.8, yaw=0 if x < 14 else 180)
    # Plaques de neige sur la pelouse
    for k, (x, z, d) in enumerate(((-6, 30, 9), (18, 46, 7), (-20, 56, 8), (4, 62, 6))):
        c.append(disc(F, f"LawnSnow{k}", (x, 0.12, z), d, 0.08, SNOW, "Snow"))
    return folder("XmasDeco", c)


# ------------------------------------------------------------------ le village (décors Blender, D140 v2)
# Pièces modélisées dans tools/blender/props_season.py ; leur place dans le repère du village est dans le manifest.
with open(os.path.join(ROOT, "assets", "export", "props", "season_manifest.json"), encoding="utf-8") as _f:
    _SEASON = json.load(_f)
SEASON_PIECES = _SEASON["pieces"]
SL = _SEASON["layout"]
INVIS = {"CanQuery": False, "CanTouch": False}
SUFFIXES = {"Snow", "Ice", "Glow", "Gold", "Bulb1", "Bulb2", "Bulb3", "Bulb4"}


def _parts_of(prefix):
    return [p for p in sorted(SEASON_PIECES)
            if p == prefix or (p.startswith(prefix + "_") and p[len(prefix) + 1:] in SUFFIXES)]


def season_pieces(V, prefix):
    """Un grand décor posé à sa place (le décor et ses pièces de neige, glace, lumières…)."""
    c = []
    for prop in _parts_of(prefix):
        m = SEASON_PIECES[prop]
        cx, cy = m["center"]
        c.append(prop_slot(V, prop, (cx, m["bottom"], cy), prop, collide=False))
    return c


def season_prop(F, name, local, prefix, yaw=0, height=None):
    """Un petit décor répété (construit à l'origine dans Blender) et ses pièces de matière, posé en `local`."""
    c = []
    parts = [SEASON_PIECES[p] for p in _parts_of(prefix)]
    full = max(m["bottom"] + m["size"][2] for m in parts) - min(m["bottom"] for m in parts)
    k = (height / full) if height else 1.0
    G = F.child(local, yaw)
    for prop in _parts_of(prefix):
        m = SEASON_PIECES[prop]
        cx, cy = m["center"]
        h = m["size"][2] * k if height else None
        c.append(prop_slot(G, f"{name}{prop[len(prefix):]}", (cx * k, m["bottom"] * k, cy * k), prop,
                           collide=False, height=h))
    return c


def collider(F, name, local, size, yaw=0):
    """Bloc invisible qui fait la collision d'un décor (les maillages, eux, ne collisionnent pas)."""
    return P(F, name, local, size, WHITE, yaw=yaw, transparency=1, extra=INVIS)


def round_collider(F, name, local, diameter, height):
    return P(F, name, local, (height, diameter, diameter), WHITE, roll=90, shape="Cylinder", transparency=1,
             extra=INVIS)


def fx_point(F, name, local, tag, attributes=None):
    return P(F, name, local, (1, 1, 1), WHITE, transparency=1, collide=False, tags=[tag], extra=INVIS,
             attributes=attributes)


def lamp_light(F, name, local, range_=24, brightness=1.3):
    """Lumière chaude d'une lanterne (allumée la nuit, tag StreetLight)."""
    return P(F, name, local, (0.4, 0.4, 0.4), WHITE, transparency=1, collide=False, tags=["StreetLight"],
             extra=INVIS, children=[light((255, 205, 140), brightness, range_)])


def face_to(x, z, tx, tz):
    """Angle (yaw) pour que le -Z local d'un objet en (x, z) regarde vers (tx, tz)."""
    return math.degrees(math.atan2(-(tx - x), -(tz - z)))


def gate_posts():
    """Les deux bouts du Mur des Colosses autour du village (où le mur droit de la ville rejoint l'arc) : les
    tours du portail sont posées dessus. Renvoie les points (x, z) du monde ; vérifie que le portail de Blender
    (LAYOUT gate_y, gate_half) tombe bien dessus."""
    t, (cx, cz), R = TOWN_WALL, SEASON_CENTER, SEASON_WALL
    j = cz - math.sqrt(R * R - (t - cx) ** 2)
    posts = [(j, t), (t, j)]
    mid = ((posts[0][0] + posts[1][0]) / 2, (posts[0][1] + posts[1][1]) / 2)
    dist = math.dist(mid, SEASON_CENTER)
    half = math.dist(posts[0], posts[1]) / 2
    assert abs(dist + SL["gate_y"]) < 0.5 and abs(half - SL["gate_half"]) < 0.5, (
        f"portail mal placé : gate_y doit valoir {-dist:.1f} et gate_half {half:.1f} (props_season.py)")
    return posts


def season_gate(V):
    """Le portail monumental (deux pièces Blender, posé entre les deux bouts du Mur des Colosses) et ce qui le fait
    vivre : mur de neige qui ferme l'arche hors saison, panneau sur le linteau, étoiles, collisions."""
    gate_posts()
    y = SL["gate_y"]
    half, tower = SL["gate_half"], SL["gate_tower_r"]
    inner = half - tower
    spring = SL["gate_spring"]
    lintel = spring + inner + 3.2
    c = season_pieces(V, "Season_Gate") + season_pieces(V, "Season_GateTowers")
    for sx in (-1, 1):
        c.append(round_collider(V, f"GateTower{sx}", (sx * half, 50, y), (tower + 2.5) * 2, 100))
        c.append(round_collider(V, f"GateCane{sx}", (sx * (inner - 1.6), 17, y - 5.6), 4.2, 34))
        c.append(round_collider(V, f"GateGuard{sx}", (sx * (half + 2.0), 12, y - tower - 9.0), 11.5, 24))
        # étoile du sapin de chaque tour
        c.append(fx_point(V, f"GateTowerStar{sx}", (sx * half, 97.4, y), "SeasonStar", {"Size": 2.3}))
    # linteau : on ne passe pas par-dessus l'arche
    c.append(collider(V, "GateLintel", (0, (spring + lintel + 10) / 2, y), (inner * 2 + 2, lintel + 10 - spring, 8)))
    c.append(P(V, "SeasonGateWall", (0, spring / 2 + 3, y), (inner * 2 + 1, spring + 6, 4), SNOW, "Snow",
               tags=["SeasonGate"]))
    c.append(fx_point(V, "SeasonSign", (0, lintel + 4.0, y - 4.4), "SeasonSign"))
    c.append(fx_point(V, "GateStar", (0, lintel + 23.5, y), "SeasonStar", {"Size": 4.6}))
    return c


def buildings(V):
    c = []
    # Atelier de Jingles (façade vers +X, porte de 7)
    wx, wy = SL["workshop"]
    c += season_pieces(V, "Season_Workshop")
    c.append(collider(V, "WorkshopBack", (wx - 10, 7.5, wy), (1.2, 13, 26)))
    for sz in (-1, 1):
        c.append(collider(V, f"WorkshopSide{sz}", (wx, 7.5, wy + sz * 12.5), (20, 13, 1.2)))
        c.append(collider(V, f"WorkshopFront{sz}", (wx + 10, 7.5, wy + sz * 8.25), (1.2, 13, 9.5)))
    c.append(lamp_light(V, "WorkshopLight", (wx, 10, wy), 34, 1.4))
    c.append(fx_point(V, "WorkshopChimney", (wx + 3.5, 25, wy - 6.5), "SeasonChimney"))
    # Écurie de Blitz (façade vers -X, porte de 10)
    sx_, sy_ = SL["stable"]
    c += season_pieces(V, "Season_Stable")
    c.append(collider(V, "StableBack", (sx_ + 11, 8, sy_), (1.2, 14, 28)))
    for sz in (-1, 1):
        c.append(collider(V, f"StableSide{sz}", (sx_, 8, sy_ + sz * 13.6), (22, 14, 1.2)))
        c.append(collider(V, f"StableFront{sz}", (sx_ - 11, 8, sy_ + sz * 9.5), (1.2, 14, 9)))
    c.append(lamp_light(V, "StableLight", (sx_, 10, sy_), 34, 1.4))
    return c


def boss_stages(V):
    """Estrades des boss (pièces Blender), leur collision et la dalle de défi (BossSpot, invisible) posée dessus."""
    c = []
    top = SL["stage_top"]
    px, pz = SL["plaza"]
    for prefix, key, boss_id in (("Season_ElfStage", "elf_stage", "ElfChief"),
                                 ("Season_ReindeerStage", "reindeer_stage", "Reindeer"),
                                 ("Season_SantaStage", "santa_stage", "Santa")):
        x, z = SL[key]
        c += season_pieces(V, prefix)
        if boss_id == "Reindeer":
            c.append(round_collider(V, boss_id + "Stage", (x, top / 2, z), 13, top))
        elif boss_id == "Santa":
            c.append(collider(V, boss_id + "Stage", (x, top / 2, z), (14, top, 12)))
        else:
            c.append(collider(V, boss_id + "Stage", (x, top / 2, z), (12, top, 12)))
        # Le boss regarde la place (Santa : l'allée, dos à son trône)
        yaw = 0 if boss_id == "Santa" else face_to(x, z, px, pz)
        slab = spot(V, boss_id + "Spot", (x, top + 0.1, z), (8, 0.2, 8), SPOT_BOSS, "BossSpot", {"BossId": boss_id},
                    yaw=yaw)
        slab["properties"]["Transparency"] = 1
        slab["properties"]["CanCollide"] = False
        c.append(slab)
    return c


def season_zone():
    """Le village SWOLE POLE : porte en sucres d'orge, allée de pavés givrés, place au sapin géant et marché de
    Noël, atelier de Jingles, écurie de Blitz, patinoire et trône de Swole Santa, forêt de sapins enneigés."""
    c = []
    V = Frame((SEASON_CENTER[0], GROUND, SEASON_CENTER[1]), SEASON_YAW)
    rnd = random.Random(140)
    # Sol de neige (collision) ; tout le reste est posé dessus
    c.append(disc(V, "SnowGround", (0, 0.04, 0), SEASON_WALL * 2 + 6, 0.16, SNOW, "Snow", collide=True))
    c += season_gate(V)
    for prefix in ("Season_Lane", "Season_LaneBanks", "Season_Plaza", "Season_GiantTree", "Season_Rink",
                   "Season_RinkIce", "Season_RinkTree"):
        c += season_pieces(V, prefix)
    c += buildings(V)
    c += boss_stages(V)
    px, pz = SL["plaza"]
    rx, rz = SL["rink"]
    # Collisions : bac du grand sapin, glace de la patinoire (glissante, SeasonController), sapin de la patinoire
    c.append(round_collider(V, "GiantTreeBase", (px, 0.8, pz), 13, 1.6))
    rink = round_collider(V, "RinkFloor", (rx, 0.25, rz), SL["rink_r"] * 2, 0.3)
    rink["properties"]["Tags"] = {"Tags": ["SeasonRink"]}
    c.append(rink)
    c.append(round_collider(V, "RinkTreeBase", (rx, 1.0, rz), 6.4, 1.6))
    # Effets (SeasonController) : aura du grand sapin, étoiles qui scintillent, fumée de cheminée
    c.append(fx_point(V, "GiantTreeFx", (px, 1.5, pz), "SeasonTreeFx", {"Height": 36.0, "Radius": 12.0}))
    c.append(fx_point(V, "GiantTreeStar", (px, 40.6, pz), "SeasonStar", {"Size": 3.0}))
    c.append(fx_point(V, "RinkTreeStar", (rx, 23.4, rz), "SeasonStar", {"Size": 1.8}))
    c.append(landmark(V, "SeasonIcon", (px, 52, pz), "Season"))
    # Allée : lanternes, barrières, sucres d'orge, bonshommes, sapins, statues de glace musclées à l'arrivée
    y0, y1 = SL["gate_y"] + 8, SL["lane_end"]
    k = 0
    z = y0
    while z < y1 - 4:
        for sx in (-1, 1):
            if k % 2 == 0:
                c += season_prop(V, f"LaneLantern{k}{sx}", (sx * 9.6, 0.1, z), "Season_Lantern", yaw=90 * sx)
                c.append(lamp_light(V, f"LaneLight{k}{sx}", (sx * 9.6, 7.6, z), 22))
            else:
                c += season_prop(V, f"LaneFence{k}{sx}", (sx * 10.6, 0.1, z), "Season_Fence", yaw=90)
                c += season_prop(V, f"LaneCane{k}{sx}", (sx * 8.4, 0.1, z + 3), "Season_Cane", yaw=90 + 90 * sx)
        if k % 3 == 1:
            sx = 1 if (k // 3) % 2 else -1
            c += season_prop(V, f"LaneSnowman{k}", (sx * 16, 0.1, z), "Season_Snowman",
                             yaw=face_to(sx * 16, z, 0, z))
        if k % 2 == 1:
            for sx in (-1, 1):
                c += season_prop(V, f"LanePine{k}{sx}", (sx * rnd.uniform(22, 30), 0.1, z + rnd.uniform(-3, 3)),
                                 ("Season_PineA", "Season_PineB", "Season_PineC")[(k + (sx > 0)) % 3],
                                 yaw=rnd.uniform(0, 360), height=rnd.uniform(14, 22))
        k += 1
        z += 8
    for sx in (-1, 1):
        c += season_prop(V, f"IceStatue{sx}", (sx * 12, 0.1, y1 + 1), "Season_IceStatue",
                         yaw=face_to(sx * 12, y1 + 1, 0, y1 - 30))
    # Marché de Noël autour de la place : 4 chalets tournés vers le sapin, bancs, lanternes, cadeaux
    for j, (ang, prefix) in enumerate(((215, "Season_ChaletCocoa"), (325, "Season_ChaletCookies"),
                                       (145, "Season_ChaletCookies"), (35, "Season_ChaletCocoa"))):
        a = math.radians(ang)
        r = SL["plaza_r"] + 9
        x, zz = px + math.cos(a) * r, pz + math.sin(a) * r
        c += season_prop(V, f"Chalet{j}", (x, 0.1, zz), prefix, yaw=face_to(x, zz, px, pz))
        c.append(lamp_light(V, f"ChaletLight{j}", (x, 4.5, zz), 16, 0.9))
    for j in range(8):
        a = math.radians(j * 45 + 22.5)
        if j in (1, 2, 5, 6):
            r = SL["plaza_r"] - 3
            x, zz = px + math.cos(a) * r, pz + math.sin(a) * r
            c += season_prop(V, f"PlazaBench{j}", (x, 0.2, zz), "Season_Bench", yaw=face_to(x, zz, px, pz) + 180)
        r = SL["plaza_r"] + 2
        x, zz = px + math.cos(a) * r, pz + math.sin(a) * r
        c += season_prop(V, f"PlazaLantern{j}", (x, 0.1, zz), "Season_Lantern", yaw=j * 45)
        c.append(lamp_light(V, f"PlazaLight{j}", (x, 7.6, zz), 24))
    for j, (x, zz) in enumerate(((-22, 24), (22, 24), (-30, -40), (30, -40))):
        c += season_prop(V, f"PlazaGifts{j}", (px + x, 0.1, pz + zz), ("Season_GiftsA", "Season_GiftsB")[j % 2],
                         yaw=j * 70)
    # Autour de la patinoire : traîneau de Santa, cadeaux, bonshommes
    c += season_prop(V, "Sleigh", (rx - 44, 0.1, rz - 14), "Season_Sleigh", yaw=35)
    c += season_prop(V, "SleighGifts", (rx - 46, 0.1, rz - 24), "Season_GiftsB", yaw=10)
    for j, (x, zz) in enumerate(((rx + 44, rz - 16), (rx - 42, rz + 24), (rx + 40, rz + 28))):
        c += season_prop(V, f"RinkSnowman{j}", (x, 0.1, zz), "Season_Snowman", yaw=face_to(x, zz, rx, rz))
    # Près des bâtiments
    ex, ez = SL["elf_stage"]
    dx, dz = SL["reindeer_stage"]
    for sz in (-1, 1):
        c += season_prop(V, f"WorkshopPine{sz}", (SL["workshop"][0] + 4, 0.1, SL["workshop"][1] + sz * 22),
                         "Season_PineB", yaw=sz * 40, height=15)
        c += season_prop(V, f"StablePine{sz}", (SL["stable"][0] - 4, 0.1, SL["stable"][1] + sz * 23),
                         "Season_PineA", yaw=sz * 60, height=17)
        c += season_prop(V, f"ElfCane{sz}", (ex + 9, 0.1, ez + sz * 9), "Season_Cane", yaw=90, height=7)
        c += season_prop(V, f"ReindeerLantern{sz}", (dx - 9, 0.1, dz + sz * 9), "Season_Lantern", yaw=-90)
        c.append(lamp_light(V, f"ReindeerLight{sz}", (dx - 9, 7.6, dz + sz * 9), 22))
    # Forêt de sapins enneigés tout autour (vue dégagée vers l'allée), congères, bonshommes
    for i in range(54):
        a = i * (360 / 54) + rnd.uniform(-2.5, 2.5)
        d = (a + 180) % 360 - 180
        if abs(abs(d) - 180) < 14:
            continue  # l'allée
        r = rnd.uniform(100, 134)
        ar = math.radians(a)
        c += season_prop(V, f"Pine{i}", (math.sin(ar) * r, 0.1, math.cos(ar) * r),
                         ("Season_PineA", "Season_PineB", "Season_PineC")[i % 3], yaw=rnd.uniform(0, 360),
                         height=rnd.uniform(16, 30))
    for i in range(18):
        a = math.radians(i * 20 + 10)
        if abs(math.degrees(a) % 360 - 180) < 20:
            continue
        r = rnd.uniform(84, 96)
        c += season_prop(V, f"Drift{i}", (math.sin(a) * r, 0.1, math.cos(a) * r),
                         ("Season_DriftA", "Season_DriftB")[i % 2], yaw=rnd.uniform(0, 360))
    for i in range(6):
        a = math.radians(i * 60 + 30)
        if abs(math.degrees(a) % 360 - 180) < 25:
            continue
        r = rnd.uniform(78, 86)
        x, zz = math.sin(a) * r, math.cos(a) * r
        c += season_prop(V, f"ForestSnowman{i}", (x, 0.1, zz), "Season_Snowman", yaw=face_to(x, zz, 0, 0), height=11)
    # Arrêt de bus du village (masqué hors saison)
    c += bus_stop(V, "BusStopSeason", (-18, 0.1, -64), "Season", yaw=-90)
    # Neige qui tombe : zone invisible au-dessus du village ; SeasonController y crée les émetteurs pendant la saison
    c.append(P(V, "Snowfall", (0, 70, 0), (240, 1, 240), WHITE, transparency=1, collide=False,
               tags=["SeasonSnow"], extra=INVISIBLE))
    return model("Season", c, attributes={"Season": "Christmas"})
