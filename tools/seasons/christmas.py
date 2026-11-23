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


# ------------------------------------------------------------------ le village
def season_gate():
    """Porte de la haie au coin nord-est : arche en sucres d'orge, mur de neige (fermé hors saison), panneau."""
    gate_at = (BORDER - SEASON_GATE_GAP / 2 - 0.5, BORDER - SEASON_GATE_GAP / 2 - 0.5)
    Fg = Frame((gate_at[0], GROUND, gate_at[1]), SEASON_YAW)
    c = []
    for sx in (-1, 1):
        c += candy_cane(Fg, f"GateCane{sx}", (sx * 10.5, 0, 0), height=14, yaw=90 if sx < 0 else -90)
        c.append(P(Fg, f"GatePier{sx}", (sx * 10.5, 7, 0), (2.4, 14, 2.4), WHITE, transparency=1, extra=INVISIBLE))
    c.append(deco(Fg, "GateBeam", (0, 15.4, 0), (24, 1.6, 1.6), PINE, "Grass"))
    for k in range(13):
        c.append(bulb(Fg, f"GateBulb{k}", (-11 + k * 1.83, 14.5, -0.95), k))
    c.append(ball(Fg, "GateBow", (0, 15.6, -1.0), 2.0, CANDY_RED, "Fabric"))
    # Mur de neige (tag SeasonGate) : plein et solide hors saison, retiré pendant la saison (SeasonService)
    c.append(P(Fg, "SeasonGateWall", (0, 4.5, 0), (19, 9, 3), SNOW, "Snow", tags=["SeasonGate"]))
    # Panneau (le client y écrit « ouvre dans … » ou le nom de la saison, SeasonController)
    c.append(P(Fg, "SeasonSign", (0, 11.2, -1.2), (1, 1, 1), WHITE, transparency=1, collide=False,
               tags=["SeasonSign"], extra=INVISIBLE))
    return c, Fg, gate_at


def workshop(F, name):
    """Atelier des lutins en pain d'épices (façade vers -Z local, 24 × 18, murs de 11)."""
    c = []
    w, d, h = 24, 18, 11
    door = 7
    c.append(P(F, name + "Floor", (0, 0.2, d / 2), (w, 0.4, d), (150, 92, 50), "WoodPlanks"))
    side = (w - door) / 2
    for sx in (-1, 1):
        c.append(P(F, f"{name}Front{sx}", (sx * (door / 2 + side / 2), h / 2, 0.5), (side, h, 1), GINGER, "Sand"))
    c.append(P(F, name + "FrontTop", (0, h - 1.5, 0.5), (door, 3, 1), GINGER, "Sand"))
    c.append(P(F, name + "Back", (0, h / 2, d - 0.5), (w, h, 1), GINGER, "Sand"))
    for sx in (-1, 1):
        c.append(P(F, f"{name}Side{sx}", (sx * (w / 2 - 0.5), h / 2, d / 2), (1, h, d), GINGER, "Sand"))
    # Toit à deux pentes (coins de pain d'épices), neige et glaçage
    rise = 7
    for sx in (-1, 1):
        c.append(W(F, f"{name}Roof{sx}", (sx * w / 4, h + rise / 2, d / 2), (d + 2, rise, w / 2 + 1), GINGER_DARK,
                   "Sand", yaw=90 * sx))
        sl = math.degrees(math.atan2(rise, w / 2 + 1))
        c.append(deco(F, f"{name}RoofSnow{sx}", (sx * (w / 4 + 0.15), h + rise / 2 + 0.35, d / 2),
                      (math.hypot(rise, w / 2 + 1) + 0.3, 0.5, d + 2.4), SNOW, "Snow", roll=-sx * sl))
    c.append(P(F, name + "Gable", (0, h + rise / 2, 0.5), (w, rise, 1), GINGER, "Sand"))
    # Glaçage : liserés blancs, fenêtres en sucre d'orge, porte rouge, cheminée
    c.append(deco(F, name + "IcingTop", (0, h + 0.1, -0.1), (w + 0.4, 0.5, 0.4), ICING))
    for sx in (-1, 1):
        c.append(deco(F, f"{name}IcingCorner{sx}", (sx * (w / 2 - 0.1), h / 2, -0.1), (0.5, h, 0.5), ICING))
        wx = sx * (door / 2 + side / 2)
        c.append(deco(F, f"{name}Window{sx}", (wx, 6, -0.05), (3.4, 3.4, 0.2), (255, 205, 110), "Neon"))
        c.append(deco(F, f"{name}WindowBar{sx}", (wx, 6, -0.2), (3.6, 0.35, 0.2), ICING))
        c.append(deco(F, f"{name}WindowBarV{sx}", (wx, 6, -0.2), (0.35, 3.6, 0.2), ICING))
        for j in range(4):
            c.append(ball(F, f"{name}Gum{sx}_{j}", (wx - 1.5 + j, 8.2, -0.3), 0.55, BULB_COLORS[(j + sx) % 4]))
    c.append(deco(F, name + "Sign", (0, h + 2.2, -0.2), (6, 2, 0.3), CANDY_RED, "Fabric"))
    c.append(P(F, name + "Chimney", (w / 4, h + rise + 1, d * 0.7), (2.6, 5, 2.6), (150, 60, 50), "Brick"))
    c.append(deco(F, name + "ChimneySnow", (w / 4, h + rise + 3.6, d * 0.7), (3.0, 0.5, 3.0), SNOW, "Snow"))
    # Intérieur chaud : établi, tapis roulant de cadeaux, lumière
    c.append(deco(F, name + "Bench", (-6, 1.8, d - 3), (8, 0.6, 3), (150, 92, 50), "WoodPlanks"))
    c.append(deco(F, name + "Belt", (5, 1.4, d - 3), (10, 0.4, 2.6), (40, 40, 46), "Rubber"))
    for j in range(4):
        c += gift(F, f"{name}BeltGift{j}", (1.5 + j * 2.4, 1.6, d - 3), (1.4, 1.2, 1.4),
                  BULB_COLORS[j % 4], yaw=j * 25)
    c.append(deco(F, name + "Lamp", (0, h - 0.6, d / 2), (2, 0.4, 2), (255, 220, 160), "Neon",
                  children=[light((255, 200, 140), 1.2, 26)]))
    return c


def stable(F, name):
    """Écurie des rennes : grange rouge, portes blanches en X, bottes de foin, haltères en bois (façade vers -Z)."""
    c = []
    w, d, h = 26, 20, 12
    door = 9
    red, white = (170, 40, 40), (245, 240, 232)
    c.append(P(F, name + "Floor", (0, 0.2, d / 2), (w, 0.4, d), (160, 130, 80), "WoodPlanks"))
    side = (w - door) / 2
    for sx in (-1, 1):
        c.append(P(F, f"{name}Front{sx}", (sx * (door / 2 + side / 2), h / 2, 0.5), (side, h, 1), red, "WoodPlanks"))
        c.append(P(F, f"{name}Side{sx}", (sx * (w / 2 - 0.5), h / 2, d / 2), (1, h, d), red, "WoodPlanks"))
        # Battants ouverts, en X blanc
        G = F.child((sx * (door / 2 + 2.2), 0, -0.9), 0)
        c.append(deco(G, f"{name}Leaf{sx}", (0, 4.2, 0), (4.4, 8.4, 0.3), red, "WoodPlanks"))
        for j, ang in enumerate((47, -47)):
            c.append(deco(G, f"{name}LeafX{sx}{j}", (0, 4.2, -0.2), (0.45, 11.5, 0.15), white, "WoodPlanks",
                          roll=ang))
    c.append(P(F, name + "FrontTop", (0, h - 1.6, 0.5), (door, 3.2, 1), red, "WoodPlanks"))
    c.append(P(F, name + "Back", (0, h / 2, d - 0.5), (w, h, 1), red, "WoodPlanks"))
    rise = 6
    for sx in (-1, 1):
        c.append(W(F, f"{name}Roof{sx}", (sx * w / 4, h + rise / 2, d / 2), (d + 2, rise, w / 2 + 1), (70, 60, 60),
                   "Slate", yaw=90 * sx))
        sl = math.degrees(math.atan2(rise, w / 2 + 1))
        c.append(deco(F, f"{name}RoofSnow{sx}", (sx * (w / 4 + 0.15), h + rise / 2 + 0.35, d / 2),
                      (math.hypot(rise, w / 2 + 1) + 0.3, 0.5, d + 2.4), SNOW, "Snow", roll=-sx * sl))
    c.append(P(F, name + "Gable", (0, h + rise / 2, 0.5), (w, rise, 1), red, "WoodPlanks"))
    c.append(deco(F, name + "Trim", (0, h + 0.1, -0.1), (w + 0.4, 0.5, 0.4), white, "WoodPlanks"))
    c.append(deco(F, name + "Loft", (0, h + 2.2, -0.15), (3, 3, 0.3), (255, 205, 110), "Neon"))
    # Intérieur : foin, mangeoire, haltère en rondins
    for j, (x, z) in enumerate(((-9, 15), (-6.5, 16), (8, 15.5))):
        c.append(deco(F, f"{name}Hay{j}", (x, 1.4, z), (3, 2, 2.2), (220, 190, 90), "Grass", yaw=j * 30))
    c.append(deco(F, name + "Trough", (0, 1.2, d - 2), (8, 1.4, 1.8), (120, 80, 50), "WoodPlanks"))
    c.append(deco(F, name + "LogBar", (6, 1.0, 6), (6, 0.5, 0.5), (110, 70, 40), "Wood", shape="Cylinder"))
    for sx in (-1, 1):
        c.append(deco(F, f"{name}LogPlate{sx}", (6 + sx * 2.6, 1.0, 6), (0.8, 2.2, 2.2), (130, 85, 50), "Wood",
                      shape="Cylinder"))
    c.append(deco(F, name + "Lamp", (0, h - 0.6, d / 2), (2, 0.4, 2), (255, 220, 160), "Neon",
                  children=[light((255, 200, 140), 1.2, 26)]))
    # Couronne géante sur le pignon
    for j in range(14):
        a = j / 14 * 2 * math.pi
        c.append(ball(F, f"{name}Wreath{j}", (math.cos(a) * 1.8, h + 2.6 + math.sin(a) * 1.8, -0.4), 1.0,
                      PINE if j % 2 else PINE_DARK))
    c.append(ball(F, name + "WreathBow", (0, h + 0.8, -0.5), 0.9, CANDY_RED))
    return c


def boss_stage(F, name, local, boss_id, yaw, color):
    """Estrade de glace d'un boss de saison (12 × 12) avec sa dalle de défi (BossSpot) et un cercle doré."""
    G = F.child(local, yaw)
    c = [
        P(G, name + "Stage", (0, 0.6, 0), (12, 1, 12), color, "Ice"),
        deco(G, name + "Trim", (0, 1.12, 0), (12.4, 0.12, 12.4), GOLD_STAR, "Metal"),
        spot(G, name + "Spot", (0, 1.6, 0), (8, 1, 8), SPOT_BOSS, "BossSpot", {"BossId": boss_id}),
    ]
    for j, (x, z) in enumerate(((-6.6, -6.6), (6.6, -6.6), (-6.6, 6.6), (6.6, 6.6))):
        c += candy_cane(G, f"{name}Cane{j}", (x, 0, z), height=4.5, yaw=45 + j * 90)
    return c


def season_zone():
    """Le village SWOLE POLE : allée des sucres d'orge, place au grand sapin, atelier de Jingles, écurie de Blitz,
    patinoire de Swole Santa au fond, forêt de sapins enneigés, neige qui tombe."""
    c = []
    V = Frame((SEASON_CENTER[0], GROUND, SEASON_CENTER[1]), SEASON_YAW)
    rnd = random.Random(140)
    # Sol de neige (au-dessus de l'herbe de la ville)
    c.append(disc(V, "SnowGround", (0, 0.04, 0), SEASON_WALL * 2 + 6, 0.16, SNOW, "Snow", collide=True))
    gate, Fg, gate_at = season_gate()
    c += gate
    # Allée des sucres d'orge : de la porte à la place
    start = math.hypot(SEASON_CENTER[0] - gate_at[0], SEASON_CENTER[1] - gate_at[1])
    lane_end = 44
    Fl = V.child((0, 0, 0))
    k = 0
    z = -start + 4
    while z < -lane_end:
        c.append(P(Fl, f"Lane{k}", (0, 0.14, z + 3), (12, 0.08, 6.02), ICE if k % 2 else (205, 232, 252), "Ice"))
        if k % 2 == 0:
            for sx in (-1, 1):
                c += candy_cane(Fl, f"LaneCane{k}{sx}", (sx * 7.8, 0.1, z + 3), height=5, yaw=0 if sx < 0 else 180)
        if k % 4 == 1:
            for sx in (-1, 1):
                c += lantern(Fl, f"LaneLantern{k}{sx}", (sx * 10, 0.1, z + 3))
        if k % 6 == 3:
            sx = 1 if (k // 6) % 2 else -1
            c += snowman(Fl, f"LaneSnowman{k}", (sx * 14, 0.1, z + 3), yaw=sx * 70, s=1.0)
        k += 1
        z += 6
    # Place du village : grand sapin, cadeaux géants empilés, bancs de neige
    c.append(disc(V, "Plaza", (0, 0.12, -14), 60, 0.12, (225, 238, 250), "Ice"))
    c += xtree(V, "GiantTree", (0, 0.2, -14), height=30, k0=1)
    for j in range(9):
        a = j / 9 * 2 * math.pi + 0.2
        r = 10.5 + (j % 2) * 1.6
        size = (2.2 + (j % 3) * 0.8, 1.8 + (j % 2) * 1.2, 2.2 + ((j + 1) % 3) * 0.8)
        c += gift(V, f"PlazaGift{j}", (math.cos(a) * r, 0.2, -14 + math.sin(a) * r), size, BULB_COLORS[j % 4],
                  ribbon=ICING if j % 2 else GOLD_STAR, yaw=j * 37)
    for j in range(8):
        a = j / 8 * 2 * math.pi + 0.39
        c += lantern(V, f"PlazaLantern{j}", (math.cos(a) * 28, 0.12, -14 + math.sin(a) * 28))
    c.append(landmark(V, "SeasonIcon", (0, 40, -14), "Season"))
    # Atelier de Jingles (à gauche en arrivant) et son estrade, tournés vers la place
    W_ = V.child((-62, 0, -6), -90)
    c += workshop(W_, "Workshop")
    c += boss_stage(V, "ElfChief", (-40, 0, -6), "ElfChief", -90, (170, 220, 245))
    # Écurie de Blitz (à droite) et son estrade
    S_ = V.child((62, 0, -6), 90)
    c += stable(S_, "Stable")
    c += boss_stage(V, "Reindeer", (40, 0, -6), "Reindeer", 90, (240, 200, 200))
    # Patinoire de Swole Santa (au fond) : glace, bourrelet de neige, sapin au centre, gradins de neige
    rink_z, rink_r = 66, 30
    c.append(disc(V, "Rink", (0, 0.22, rink_z), rink_r * 2, 0.2, (200, 232, 252), "Glacier", collide=True))
    n = 36
    for j in range(n):
        a = j / n * 2 * math.pi
        G = V.child((math.sin(a) * (rink_r + 1), 0, rink_z + math.cos(a) * (rink_r + 1)), math.degrees(a))
        if abs(math.degrees(a) - 180) < 9:
            continue  # entrée de la patinoire (côté place)
        c.append(P(G, f"RinkBank{j}", (0, 0.9, 0), (5.6, 1.8, 2.2), SNOW, "Snow"))
        if j % 3 == 0:
            c.append(bulb(G, f"RinkBulb{j}", (0, 2.0, 0), j, d=0.6))
    for j in range(3):
        for side in (-1, 1):
            a = math.radians(side * (50 + j * 22))
            G = V.child((math.sin(a) * (rink_r + 6), 0, rink_z + math.cos(a) * (rink_r + 6)), math.degrees(a))
            c.append(P(G, f"RinkStand{j}{side}", (0, 1.4, 0), (12, 2.8, 4), SNOW_SHADE, "Snow"))
            c.append(P(G, f"RinkStandTop{j}{side}", (0, 3.4, 2), (12, 1.4, 2.4), SNOW_SHADE, "Snow"))
    c += xtree(V, "RinkTree", (0, 0.32, rink_z), height=22, k0=2)
    # Traîneau de Santa garé près de la patinoire
    T = V.child((-36, 0, 52), 30)
    c.append(deco(T, "SleighBody", (0, 2.4, 0), (5, 2.4, 9), CANDY_RED, "SmoothPlastic"))
    c.append(deco(T, "SleighSeat", (0, 3.4, 2.4), (5, 2, 2.4), (150, 25, 35), "Fabric"))
    c.append(deco(T, "SleighFront", (0, 3.2, -4.6), (5, 3, 1), CANDY_RED, "SmoothPlastic", pitch=-25))
    for sx in (-1, 1):
        c.append(deco(T, f"SleighRunner{sx}", (sx * 2.2, 0.6, 0), (0.4, 0.4, 11), GOLD_STAR, "Metal"))
        c.append(deco(T, f"SleighTrim{sx}", (sx * 2.55, 3.4, 0), (0.15, 0.4, 9), GOLD_STAR, "Metal"))
    c += gift(T, "SleighSack", (0, 3.6, 1.0), (3, 2.6, 2.6), (120, 80, 50), ribbon=GOLD_STAR)
    # Forêt de sapins enneigés et bonshommes de neige tout autour (vue dégagée vers l'allée)
    for i in range(46):
        a = i * (360 / 46) + rnd.uniform(-3, 3)
        d = (a + 180) % 360 - 180
        if abs(abs(d) - 180) < 16:
            continue  # l'allée
        r = rnd.uniform(102, 138)
        ar = math.radians(a)
        c += pine(V, f"Pine{i}", (math.sin(ar) * r, 0.1, math.cos(ar) * r), rnd.uniform(14, 24), k=i)
    for i in range(8):
        a = math.radians(i * 45 + 22)
        r = rnd.uniform(82, 92)
        if abs(math.degrees(a) % 360 - 180) < 25:
            continue
        c += snowman(V, f"ForestSnowman{i}", (math.sin(a) * r, 0.1, math.cos(a) * r), yaw=i * 45 + 180, s=1.2)
    # Arrêt de bus du village (masqué hors saison)
    c += bus_stop(V, "BusStopSeason", (-18, 0.1, -60), "Season", yaw=-90)
    # Neige qui tombe : zone invisible au-dessus du village ; SeasonController y crée l'émetteur pendant la saison
    c.append(P(V, "Snowfall", (0, 70, 0), (240, 1, 240), WHITE, transparency=1, collide=False,
               tags=["SeasonSnow"], extra=INVISIBLE))
    return model("Season", c, attributes={"Season": "Christmas"})
