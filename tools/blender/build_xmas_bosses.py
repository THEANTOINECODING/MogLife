"""
Les boss de Noël de MOG LIFE (D140, design/02_MECANIQUES/SAISONS.md), même style que les boss de stade
(build_bosses.py : low poly PS1, atlas peint, anatomie de « bro ») avec leurs propres cases de texture :
- ElfChief (Jingles, chef des lutins) : petit mais énorme, tête et oreilles pointues, bonnet à grelot qui retombe,
  collants rayés, chaussures à bout recourbé, haltère à disques de bonbon à la menthe.
- Reindeer (Rudolph, renne bodybuildé) : tête de renne (museau, nez rouge, grands bois ramifiés), fourrure claire sur
  le poitrail, collier à grelots, sabots, short de boxe.
- Santa (Swole Santa) : le plus massif, barbe blanche, bonnet à pompon, bretelles, col de fourrure et cape,
  ceinture à boucle d'or, pantalon rouge, bottes à revers de fourrure, gants blancs.
Les pièces de la tête (barbe, bonnet, bois...) portent la propriété « bone » = "Head" : rig_bosses.py les attache à
l'os de la tête même quand elles descendent sur le torse.
À exécuter dans Blender (chaque boss dans sa collection). Avec XMAS_LIBRARY = True : définitions seulement.
Variable optionnelle ONLY = ["Santa", ...].
"""
import bpy, math, random
from mathutils import Vector

BOSSES_LIBRARY = True
_BOSSES = r"C:\Users\antoi\Documents\MogLife\tools\blender\build_bosses.py"
exec(compile(open(_BOSSES, encoding="utf-8").read(), _BOSSES, "exec"), globals())


# ------------------------------------------------------------------ cases de texture de Noël (lignes 3 et 4)
def _stripes(c1, c2, period, diagonal=False, horizontal=False):
    def fn(x, y):
        k = (x + y) if diagonal else (y if horizontal else x)
        return lit(noise(c1 if (k // period) % 2 == 0 else c2, 0.02), y)
    return fn


def _fur(base, amt=0.06):
    def fn(x, y):
        c = noise(base, amt)
        if (x * 7 + y * 3) % 11 == 0:
            c = darker(c, 0.9)
        return lit(c, y, LIT_AMT * 0.6)
    return fn


def _beard(x, y):
    c = noise((0.96, 0.96, 0.95), 0.03)
    if (x + (y // 4)) % 5 == 0:
        c = (0.84, 0.86, 0.9)  # mèches
    return lit(c, y, LIT_AMT * 0.5)


def _antler(x, y):
    c = noise((0.82, 0.7, 0.52), 0.04)
    if y % 9 in (0, 1):
        c = darker(c, 0.82)  # anneaux de croissance
    return lit(c, y)


def _peppermint(x, y):
    a = math.atan2(y - 15.5, x - 15.5)
    return (0.92, 0.1, 0.14) if int((a + math.pi) / (2 * math.pi) * 8) % 2 == 0 else (0.98, 0.97, 0.95)


XMAS_CELLS = {
    "candy": (0, 3, _stripes((0.88, 0.12, 0.16), (0.98, 0.96, 0.94), 5, diagonal=True)),
    "tights": (1, 3, _stripes((0.86, 0.12, 0.16), (0.98, 0.96, 0.94), 4, horizontal=True)),
    "elfgreen": (2, 3, lambda x, y: lit(noise((0.12, 0.56, 0.26), 0.025), y)),
    "elfgreen2": (3, 3, lambda x, y: lit(noise((0.07, 0.38, 0.17), 0.025), y)),
    "fur": (4, 3, _fur((0.97, 0.96, 0.93))),
    "beard": (5, 3, _beard),
    "santared": (6, 3, lambda x, y: lit(noise((0.78, 0.08, 0.12), 0.03), y)),
    "leather": (7, 3, lambda x, y: lit(noise((0.07, 0.06, 0.06), 0.02), y)),
    "furlight": (0, 4, _fur((0.9, 0.8, 0.64))),
    "antler": (1, 4, _antler),
    "hoof": (2, 4, lambda x, y: lit(noise((0.16, 0.11, 0.08), 0.03), y)),
    "nose": (3, 4, lambda x, y: (1.0, 0.55, 0.55) if (x - 11) ** 2 + (y - 21) ** 2 < 14 else lit((0.86, 0.06, 0.08), y)),
    "cheek": (4, 4, lambda x, y: noise((0.96, 0.52, 0.5), 0.02)),
    "pepper": (5, 4, _peppermint),
    "reinfur": (6, 4, _fur((0.5, 0.31, 0.18), 0.04)),
}

_paint_bro_atlas = paint_bro_atlas


def paint_bro_atlas(name, cfg):  # noqa: F811 : build_bro appelle celle-ci (cases de Noël en plus)
    a = _paint_bro_atlas(name, cfg)
    for key, (cx, cy, fn) in XMAS_CELLS.items():
        a.cell(key, cx, cy, fn)
    return a


def head_piece(o):
    o["bone"] = "Head"
    return o


def hand_piece(o, side):
    o["bone"] = ("Left" if side > 0 else "Right") + "Hand"
    return o


def chain(b, pts, radii, cell, sides=8, bone=None):
    """Suite de prismes (bonnet qui retombe, bois de renne...)."""
    made = []
    for i in range(len(pts) - 1):
        o = b.make(prism(pts[i], pts[i + 1], radii[i], radii[i + 1], sides), cell)
        if bone:
            o["bone"] = bone
        made.append(o)
    return made


def floppy_hat(b, g, cell, brim, length=1.0, lean=1.0, side=0.0, sides=10):
    """Bonnet qui retombe vers l'arrière (et sur le côté) : bord de fourrure, pointe."""
    r, z, hy = g["head_r"], g["head_z"], g["hy"]
    z0 = z + r * 0.5
    L = length
    pts = [(0, hy + 0.02, z0), (side * 0.1 * L, hy + 0.12 * L, z0 + r * 0.9 * L),
           (side * 0.35 * L, hy + 0.45 * L * lean, z0 + r * 1.55 * L), (side * 0.7 * L, hy + 0.95 * L * lean, z0 + r * 1.6 * L),
           (side * 0.95 * L, hy + 1.3 * L * lean, z0 + r * 1.05 * L)]
    radii = [r * 0.98, r * 0.72, r * 0.45, r * 0.26, r * 0.1]
    chain(b, pts, radii, cell, sides, bone="Head")
    head_piece(b.make(ring((0, hy + 0.02, z0), r * 1.02, r * 0.22, r * 0.38, sides + 2), brim))
    return Vector(pts[-1])


# ------------------------------------------------------------------ Jingles, chef des lutins
def elf_extras(b, g):
    r, z, hy, sx = g["head_r"], g["head_z"], g["hy"], (-1, 1)
    tip = floppy_hat(b, g, "elfgreen", "fur", length=1.15, lean=1.0, side=0.35)
    head_piece(b.make(lowsphere(tuple(tip), (0.2, 0.2, 0.2), 8, 6), "gold"))                  # grelot
    head_piece(b.make(lowsphere(tuple(tip + Vector((0, 0, -0.17))), (0.07, 0.07, 0.05), 6, 4), "black"))
    for s in sx:
        # Grandes oreilles pointues
        head_piece(b.make(pyramid((r * 0.78 * s, hy + 0.05, z), (r * 2.0 * s, hy + 0.25, z + r * 0.75), 0.12, r * 0.28), "skin"))
        # Joues roses, mèches rousses sous le bonnet
        head_piece(b.make(lowsphere((r * 0.5 * s, g["jaw_front"] + 0.1, z - r * 0.25), (0.13, 0.05, 0.09), 6, 4), "cheek"))
        for k in range(3):
            head_piece(b.make(pyramid((r * (0.55 + k * 0.12) * s, hy + 0.05 + k * 0.12, z + r * 0.45),
                                      (r * (0.75 + k * 0.1) * s, hy + 0.1 + k * 0.15, z + r * 0.05), 0.09, 0.07), "hair"))
    # Col à pointes rouge et vert
    top, nr = g["top"], g["neck_r"]
    for i in range(10):
        a = 2 * math.pi * i / 10
        base = (math.cos(a) * (nr + 0.32), math.sin(a) * (nr + 0.32) - 0.02, top + 0.05)
        b.make(pyramid(base, (math.cos(a) * (nr + 0.62), math.sin(a) * (nr + 0.62), top - 0.32), 0.15, 0.04),
               ("santared", "elfgreen2")[i % 2])
    # Ceinture à boucle d'or
    bz = g["hip_z"] + 0.42
    b.make(ring((0, 0, bz), g["hip_w"] * 0.62 + 0.1, 0.14, 0.24, 12), "leather")
    b.make(block((0, -g["torso_d"] * 0.62, bz), (0.34, 0.08, 0.3)), "gold")
    b.make(block((0, -g["torso_d"] * 0.66, bz), (0.18, 0.06, 0.15)), "leather")
    # Chaussures à bout recourbé et grelot
    for s in sx:
        x = g["leg_x"] * s
        b.make(prism((x, -0.25, 0.14), (x, -0.75, 0.2), 0.2, 0.12, 6), "elfgreen")
        b.make(prism((x, -0.75, 0.2), (x, -0.98, 0.45), 0.12, 0.05, 6), "elfgreen")
        b.make(lowsphere((x, -0.98, 0.5), (0.08, 0.08, 0.08), 6, 4), "gold")
        # Manchettes de fourrure aux poignets
        sh, el, wr = g["arms"][s]
        b.make(prism(tuple(el.lerp(wr, 0.78)), tuple(wr), g["calf_r"] * 1.2, g["calf_r"] * 1.2, 8), "fur")
    # Haltère à disques de bonbon à la menthe dans la main droite
    sh, el, wr = g["arms"][-1]
    d = (wr - el).normalized()
    c = wr + d * 0.2 + Vector((0, -0.12, 0))
    hand_piece(b.make(prism(tuple(c - Vector((0.55, 0, 0))), tuple(c + Vector((0.55, 0, 0))), 0.06, 0.06, 6), "white"), -1)
    for k in (-1, 1):
        p = c + Vector((k * 0.48, 0, 0))
        hand_piece(b.make(prism(tuple(p - Vector((0.08, 0, 0))), tuple(p + Vector((0.08, 0, 0))), 0.42, 0.42, 12), "pepper"), -1)


# ------------------------------------------------------------------ Rudolph, le renne bodybuildé
def antler(b, s, base):
    """Bois ramifié (vers le haut, l'extérieur et un peu l'arrière), andouillers vers l'avant."""
    p = [Vector(base)]
    for k, (dx, dy, dz) in enumerate(((0.25, 0.05, 0.45), (0.35, 0.18, 0.45), (0.3, 0.22, 0.4), (0.15, 0.2, 0.4))):
        p.append(p[-1] + Vector((dx * s, dy, dz)))
    chain(b, [tuple(v) for v in p], [0.11, 0.1, 0.085, 0.07, 0.04], "antler", 6, bone="Head")
    for k, (t, dv) in enumerate(((1, (0.05, -0.38, 0.32)), (2, (0.12 * s, -0.3, 0.42)), (3, (0.28 * s, -0.12, 0.35)),
                                 (2, (0.32 * s, 0.05, 0.2)))):
        q = p[t]
        tip = q + Vector((dv[0] * (s if k == 0 else 1), dv[1], dv[2]))
        head_piece(b.make(prism(tuple(q), tuple(tip), 0.07, 0.025, 5), "antler"))


def reindeer_extras(b, g):
    r, z, hy, sx = g["head_r"], g["head_z"], g["hy"], (-1, 1)
    head_piece(b.make(lowsphere((0, hy, z), (r * 0.82, r * 0.95, r * 0.85), 10, 8), "reinfur"))           # crâne
    head_piece(b.make(block((0, hy - r * 0.95, z - r * 0.38), (r * 0.95, r * 1.25, r * 0.72), taper_top=0.82,
                            taper_depth=0.9), "furlight"))                                              # museau
    head_piece(b.make(block((0, hy - r * 0.55, z + r * 0.1), (r * 0.8, r * 0.7, r * 0.55), taper_top=0.85), "reinfur"))
    head_piece(b.make(lowsphere((0, hy - r * 1.62, z - r * 0.22), (r * 0.3, r * 0.24, r * 0.26), 8, 6), "nose"))  # nez
    head_piece(b.make(block((0, hy - r * 1.5, z - r * 0.66), (r * 0.55, 0.05, 0.05)), "black"))          # sourire
    head_piece(b.make(block((r * 0.15, hy - r * 1.52, z - r * 0.62), (0.1, 0.04, 0.08)), "teeth"))
    for s in sx:
        ey = Vector((r * 0.42 * s, hy - r * 0.68, z + r * 0.2))
        head_piece(b.make(lowsphere(tuple(ey), (r * 0.24, r * 0.2, r * 0.26)), "white"))
        head_piece(b.make(lowsphere(tuple(ey + Vector((0, -r * 0.17, -0.01))), (r * 0.15, r * 0.06, r * 0.17), 8, 4), "black"))
        head_piece(b.make(lowsphere(tuple(ey + Vector((s * 0.02, -r * 0.22, r * 0.07))), (0.035, 0.02, 0.035), 4, 3), "white"))
        head_piece(b.make(block(tuple(ey + Vector((0, -0.04, r * 0.3))), (r * 0.42, 0.08, 0.07), lean_top=0.0), "hoof"))  # sourcil
        # Oreilles à l'horizontale, intérieur clair
        head_piece(b.make(lowsphere((r * 1.05 * s, hy + 0.08, z + r * 0.38), (r * 0.5, r * 0.14, r * 0.22), 8, 4), "reinfur"))
        head_piece(b.make(lowsphere((r * 1.05 * s, hy + 0.01, z + r * 0.38), (r * 0.36, r * 0.08, r * 0.14), 6, 4), "furlight"))
        antler(b, s, (r * 0.4 * s, hy + 0.08, z + r * 0.7))
    # Mèche sur le front
    for k in range(4):
        head_piece(b.make(pyramid((r * (-0.24 + k * 0.16), hy - r * 0.6, z + r * 0.62),
                                  (r * (-0.2 + k * 0.16), hy - r * 0.95, z + r * 0.35), 0.08, 0.05), "furlight"))
    # Poitrail de fourrure claire : touffes arrondies sur le sternum
    top, td = g["top"], g["torso_d"]
    for k, (x, dz, rr) in enumerate(((0, -0.55, 0.34), (-0.2, -0.85, 0.26), (0.2, -0.85, 0.26), (0, -1.1, 0.24))):
        b.make(lowsphere((x, -td * 0.5, top + dz), (rr * 1.1, 0.16, rr), 8, 6), "furlight")
    # Collier à grelots
    b.make(ring((0, 0, top + 0.05), g["neck_r"] * 1.25 + 0.12, 0.12, 0.22, 12), "santared")
    for k in range(5):
        a = math.pi * (1.25 + 0.125 * k)
        b.make(lowsphere((math.cos(a) * (g["neck_r"] * 1.25 + 0.15), math.sin(a) * (g["neck_r"] * 1.25 + 0.15), top - 0.12),
                         (0.11, 0.11, 0.11), 8, 6), "gold")
    # Ceinture blanche du short de boxe, queue en pompon
    b.make(ring((0, 0, g["hip_z"] + 0.45), g["hip_w"] * 0.62 + 0.12, 0.14, 0.26, 12), "fur")
    b.make(lowsphere((0, td * 0.55, g["hip_z"] + 0.15), (0.2, 0.18, 0.24), 8, 6), "furlight")
    # Sabots aux mains
    for s in sx:
        sh, el, wr = g["arms"][s]
        d = (wr - el).normalized()
        b.make(prism(tuple(wr - d * 0.05), tuple(wr + d * 0.42), 0.3, 0.26, 8), "hoof")


# ------------------------------------------------------------------ Swole Santa
def santa_extras(b, g):
    r, z, hy, sx = g["head_r"], g["head_z"], g["hy"], (-1, 1)
    jf, jz, jh, jw = g["jaw_front"], g["jaw_z"], g["jaw_h"], g.get("jaw_w", 1.2)
    tip = floppy_hat(b, g, "santared", "fur", length=1.25, lean=0.9, side=-0.55, sides=12)
    head_piece(b.make(lowsphere(tuple(tip), (0.3, 0.3, 0.3), 10, 8), "fur"))                       # pompon
    # Barbe : grosse masse sous la mâchoire, pointes, favoris, moustache, sourcils blancs
    head_piece(b.make(lowsphere((0, jf + 0.18, jz - jh * 0.35), (0.72, 0.42, jh * 1.15), 10, 8), "beard"))
    for k in range(5):
        x = (k - 2) * 0.24
        head_piece(b.make(pyramid((x, jf + 0.1, jz - jh * 0.9), (x * 0.8, jf + 0.25, jz - jh * 2.0 + abs(k - 2) * 0.12),
                                  0.15, 0.12), "beard"))
    for s in sx:
        head_piece(b.make(block((r * 0.7 * s, hy - 0.05, z - r * 0.35), (0.18, r * 0.8, r * 0.9)), "beard"))       # favoris
        head_piece(b.make(lowsphere((0.2 * s, jf - 0.06, jz + jh * 0.42), (0.26, 0.12, 0.1), 8, 4), "beard"))     # moustache
        head_piece(b.make(lowsphere((0.42 * s, jf + 0.0, jz + jh * 0.32), (0.14, 0.1, 0.08), 6, 4), "beard"))
        head_piece(b.make(block((r * 0.34 * s, hy - r * 0.9, z + r * 0.38), (r * 0.5, 0.1, 0.1)), "beard"))     # sourcils
        head_piece(b.make(lowsphere((r * 0.5 * s, jf + 0.12, z - r * 0.15), (0.12, 0.05, 0.08), 6, 4), "cheek"))
    head_piece(b.make(lowsphere((0, hy - r * 1.05, z - r * 0.12), (0.12, 0.1, 0.1), 6, 4), "cheek"))         # nez rond
    # Col de fourrure et cape rouge
    top, td, cw = g["top"], g["torso_d"], g["chest_w"]
    b.make(ring((0, 0.05, top + 0.02), g["neck_r"] + 0.75, 0.5, 0.45, 14), "fur")
    b.make(block((0, td * 0.72, (top + g["hip_z"]) / 2 - 0.1), (cw * 1.15, 0.14, top - g["hip_z"] + 1.0), taper_top=0.75),
           "santared")
    b.make(block((0, td * 0.74, g["hip_z"] - 0.32), (cw * 1.18, 0.2, 0.3)), "fur")
    # Bretelles
    for s in sx:
        b.make(prism((cw * 0.2 * s, -td * 0.55, g["hip_z"] + 0.55), (cw * 0.3 * s, -td * 0.45, top + 0.05), 0.09, 0.09, 4),
               "santared")
        b.make(block((cw * 0.2 * s, -td * 0.58, g["hip_z"] + 0.62), (0.16, 0.05, 0.14)), "gold")
    # Ceinture noire à grosse boucle d'or
    bz = g["hip_z"] + 0.4
    b.make(ring((0, 0, bz), g["hip_w"] * 0.62 + 0.22, 0.2, 0.42, 14), "leather")
    b.make(block((0, -td * 0.58, bz), (0.62, 0.1, 0.52)), "gold")
    b.make(block((0, -td * 0.62, bz), (0.36, 0.08, 0.28)), "leather")
    # Bottes noires à revers de fourrure, gants blancs
    for s in sx:
        x = g["leg_x"] * s
        b.make(prism((x, 0, g["foot_h"] - 0.05), (x, 0, g["knee_z"] - 0.1), g["calf_r"] * 1.2, g["calf_r"] * 1.28, 10), "leather")
        b.make(ring((x, 0, g["knee_z"] - 0.12), g["calf_r"] * 1.42, 0.16, 0.3, 10), "fur")
        sh, el, wr = g["arms"][s]
        d = (wr - el).normalized()
        b.make(prism(tuple(wr - d * 0.05), tuple(wr + d * 0.55), 0.36, 0.33, 8), "fur")
        b.make(prism(tuple(el.lerp(wr, 0.72)), tuple(wr), 0.3, 0.3, 10), "fur")


XMAS_BOSSES = {
    "ElfChief": dict(scale=1.25, skin=(0.98, 0.78, 0.64), iris=(0.2, 0.55, 0.3), hair=(0.86, 0.42, 0.12),
                     top="tank", top_color=(0.12, 0.56, 0.26), shorts=(0.07, 0.38, 0.17), shoe=(0.12, 0.5, 0.24),
                     leg_cell="tights", mouth="grin",
                     leg=0.3, leg_len=1.25, hip_w=0.95, waist_w=0.95, chest_w=1.75, shoulder_w=2.35, torso_d=0.85,
                     torso_h=1.5, pec=0.4, lat=0.38, trap=0.6, delt=0.42, bicep=0.4, forearm=0.26, fist=0.34,
                     ua_len=0.85, fa_len=0.8, neck_r=0.25, head_r=0.52, head_fwd=0.1, jaw_w=0.72, jaw_h=0.42,
                     jaw_fwd=0.04, eye_r=0.19, extras=elf_extras),
    "Reindeer": dict(scale=1.55, skin=(0.52, 0.32, 0.19), hair=(0.4, 0.26, 0.15), top="none",
                     shorts=(0.78, 0.1, 0.14), shoe=(0.16, 0.11, 0.08), head="none",
                     leg=0.6, leg_len=1.9, hip_w=1.0, waist_w=1.1, chest_w=2.2, shoulder_w=3.0, torso_d=1.15,
                     torso_h=2.0, pec=0.58, lat=0.55, trap=0.75, delt=0.55, bicep=0.5, forearm=0.32, fist=0.4,
                     ua_len=1.1, fa_len=1.0, neck_r=0.38, head_r=0.62, head_fwd=0.35, jaw_w=0.8, jaw_h=0.5, jaw_fwd=0.1, eye_r=0.16,
                     extras=reindeer_extras),
    "Santa": dict(scale=2.0, skin=(0.98, 0.75, 0.62), iris=(0.25, 0.5, 0.85), hair=(0.95, 0.95, 0.95), top="none",
                  shorts=(0.78, 0.08, 0.12), shoe=(0.07, 0.06, 0.06), leg_cell="santared", mouth="grin",
                  leg=0.9, leg_len=1.6, hip_w=1.15, waist_w=1.45, chest_w=3.0, shoulder_w=4.0, torso_d=1.55,
                  torso_h=2.3, pec=0.9, lat=0.85, trap=1.5, delt=0.85, bicep=0.85, forearm=0.5, fist=0.55,
                  ua_len=1.4, fa_len=1.15, neck_r=0.5, head_r=0.5, jaw_w=1.2, jaw_h=0.7, jaw_fwd=0.3, eye_r=0.15,
                  extras=santa_extras),
}

if not globals().get("XMAS_LIBRARY"):
    ONLY = globals().get("ONLY") or list(XMAS_BOSSES)
    offset = 0.0
    for name in ONLY:
        b = build_bro(name, XMAS_BOSSES[name])
        for o in b.col.objects:
            o.location.x = offset
        offset += 6 + XMAS_BOSSES[name]["scale"] * 3
        print(f"{name}: {len(b.col.objects)} pièces, {b.tris()} triangles")
