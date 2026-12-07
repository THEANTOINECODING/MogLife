"""Rendus 3D des produits Robux pour les icônes de la boutique (fond transparent, sans texte).

    blender -b --factory-startup --python tools/blender/render_store_products.py

Variables : MOG_ICONS (défaut : tous), MOG_PX (défaut : 1024).
Sortie : assets/export/store_icons/raw/<produit>.png, composées ensuite par tools/make_store_icons_v2.py.
Les coffres des packs de Cash reprennent les réglages de src/shared/Config/Store.luau (Chests, D137).
"""
import bpy, bmesh, os, math, random
from mathutils import Vector, Matrix

ROOT = r"C:\Users\antoi\Documents\MogLife"
OUT = os.path.join(ROOT, "assets", "export", "store_icons", "raw")
os.makedirs(OUT, exist_ok=True)
px = int(os.environ.get("MOG_PX", "1024"))


def srgb(r, g, b):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b))


# ------------------------------------------------------------------ matériaux
_mats = {}


def mat(name, color, metal=0.0, rough=0.5, emit=0.0, coat=0.0):
    key = (name, color, metal, rough, emit)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if coat:
        for k in ("Coat Weight", "Clearcoat"):
            if k in bsdf.inputs:
                bsdf.inputs[k].default_value = coat
    if emit:
        for k in ("Emission Color", "Emission"):
            if k in bsdf.inputs:
                bsdf.inputs[k].default_value = (*color, 1)
                break
        bsdf.inputs["Emission Strength"].default_value = emit
    _mats[key] = m
    return m


GOLD = lambda: mat("Gold", srgb(255, 200, 50), 1.0, 0.2)
GOLD_DARK = lambda: mat("GoldDark", srgb(205, 140, 30), 1.0, 0.3)
CHROME = lambda: mat("Chrome", srgb(220, 225, 235), 1.0, 0.12)
RUBBER = lambda: mat("Rubber", srgb(30, 30, 36), 0.0, 0.55, coat=0.3)

# ------------------------------------------------------------------ géométrie
made = []


def finish(obj, m, bevel=0.0, segments=3, smooth=True):
    obj.data.materials.append(m)
    if bevel:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
        try:
            obj.data.set_sharp_from_angle(angle=math.radians(40))
        except AttributeError:
            pass
    made.append(obj)
    return obj


def place(obj, loc=(0, 0, 0), rot=(0, 0, 0), scale=None):
    obj.location = loc
    obj.rotation_euler = rot
    if scale:
        obj.scale = scale
    return obj


def box(size, m, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.04):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(place(o, loc, rot), m, bevel)


def cyl(r, depth, m, loc=(0, 0, 0), rot=(0, 0, 0), verts=40, bevel=0.03):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth)
    return finish(place(bpy.context.object, loc, rot), m, bevel)


def sphere(r, m, loc=(0, 0, 0), sub=3, scale=None):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r)
    return finish(place(bpy.context.object, loc, scale=scale), m, 0, smooth=sub > 1)


def gem(r, m, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r)
    o = finish(place(bpy.context.object, loc, rot, (1, 1, 1.25)), m, 0, smooth=False)
    return o


def torus(R, r, m, loc=(0, 0, 0), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=48, minor_segments=16)
    return finish(place(bpy.context.object, loc, rot), m, 0)


def cone(r1, r2, depth, m, loc=(0, 0, 0), rot=(0, 0, 0), verts=40):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth)
    return finish(place(bpy.context.object, loc, rot), m, 0.02)


def lathe(profile, m, loc=(0, 0, 0), steps=48):
    """profile : liste de (rayon, hauteur), de bas en haut ; surface de révolution autour de Z"""
    mesh = bpy.data.meshes.new("Lathe")
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        ring = [bm.verts.new((r * math.cos(2 * math.pi * k / steps), r * math.sin(2 * math.pi * k / steps), z))
                for k in range(steps)]
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(steps):
            bm.faces.new((a[k], a[(k + 1) % steps], b[(k + 1) % steps], b[k]))
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("Lathe", mesh)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    return finish(o, m, 0)


def prism(points, depth, m, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.05):
    """Polygone 2D (x, z) extrudé en épaisseur (y)"""
    mesh = bpy.data.meshes.new("Prism")
    bm = bmesh.new()
    front = [bm.verts.new((x, -depth / 2, z)) for x, z in points]
    back = [bm.verts.new((x, depth / 2, z)) for x, z in points]
    bm.faces.new(front[::-1])
    bm.faces.new(back)
    n = len(points)
    for k in range(n):
        bm.faces.new((front[k], front[(k + 1) % n], back[(k + 1) % n], back[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("Prism", mesh)
    bpy.context.scene.collection.objects.link(o)
    place(o, loc, rot)
    return finish(o, m, bevel, smooth=False)


def coin(loc, rot=(0, 0, 0), r=0.32):
    c = cyl(r, 0.07, GOLD(), loc, rot, verts=32, bevel=0.018)
    return c


def cyl_raw(r, depth):
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=r, depth=depth, rotation=(0, math.pi / 2, 0))
    o = bpy.context.object
    bpy.ops.object.transform_apply(rotation=True)
    return o


def torus_raw(R, r):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=48, minor_segments=12,
                                     rotation=(0, math.pi / 2, 0))
    o = bpy.context.object
    bpy.ops.object.transform_apply(rotation=True)
    return o


def half_up(o):
    """Garde la moitié z >= 0 d'un objet (couvercle bombé), face plate refermée"""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(0, 0, -1),
                           clear_outer=True)
    edges = [e for e in bm.edges if e.is_boundary]
    if edges:
        try:
            bmesh.ops.holes_fill(bm, edges=edges)
        except Exception:
            pass
    bm.to_mesh(o.data)
    bm.free()
    return o


# ------------------------------------------------------------------ objets
def chest(spec, seed):
    """Coffre au trésor ouvert (mêmes réglages que les coffres de la boutique en jeu)"""
    rnd = random.Random(seed)
    s = spec["scale"]
    body = mat("Wood", spec["body"], 0.0, 0.6)
    band = mat("Band", spec["band"], 1.0, 0.3)
    W, D, H = 2.6 * s, 1.7 * s, 1.25 * s
    box((W, D, H), body, (0, 0, H / 2), bevel=0.06 * s)
    for x in (-W * 0.36, W * 0.36):
        box((0.16 * s, D + 0.06, H + 0.04), band, (x, 0, H / 2), bevel=0.03)
    box((W + 0.06, D + 0.06, 0.14 * s), band, (0, 0, H - 0.07 * s), bevel=0.03)
    # Serrure
    box((0.36 * s, 0.1, 0.42 * s), band, (0, -D / 2 - 0.05, H * 0.72), bevel=0.04)
    # Couvercle (demi-cylindre) ouvert vers l'arrière
    a = math.radians(spec["open"])
    hinge = Vector((0, D / 2, H))
    lid_r = D / 2
    lid = half_up(cyl_raw(lid_r, W))
    finish(lid, body, 0.04)
    lid_band = []
    for x in (-W * 0.36, W * 0.36):
        t = half_up(torus_raw(lid_r + 0.02, 0.07 * s))
        t.location = (x, 0, 0)
        finish(t, band, 0)
        lid_band.append(t)
    pivot = bpy.data.objects.new("LidPivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    pivot.location = hinge
    for o in [lid] + lid_band:
        o.location = Vector(o.location) + Vector((0, 0, 0)) - Vector((0, D / 2, 0))
        o.parent = pivot
        o.location = Vector((o.location.x, o.location.y, o.location.z))
    pivot.rotation_euler = (-a, 0, 0)
    made.append(pivot)
    # Tas d'or
    top = H + spec["overflow"] * s
    for _ in range(spec["heap"] * 3):
        u, v = rnd.uniform(-0.45, 0.45), rnd.uniform(-0.4, 0.4)
        z = H - 0.05 + (top - H + 0.05) * (1 - (abs(u) / 0.5) ** 2) * (1 - (abs(v) / 0.45) ** 2) * rnd.uniform(0.7, 1)
        coin((u * W, v * D, z), (rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(0, 3)), 0.27 * s)
    for k in range(spec["coins"]):
        u = (k / max(spec["coins"] - 1, 1) - 0.5) * 0.8
        coin((u * W, rnd.uniform(-0.25, 0.15) * D, top + 0.1), (math.pi / 2 + rnd.uniform(-0.3, 0.3), 0, rnd.uniform(-0.6, 0.6)),
             0.3 * s)
    for k in range(spec["bars"]):
        box((0.7 * s, 0.32 * s, 0.22 * s), GOLD(), ((k - (spec["bars"] - 1) / 2) * 0.75 * s, rnd.uniform(-0.2, 0.1) * D,
                                                     top + 0.05), (0.3, rnd.uniform(-0.2, 0.2), rnd.uniform(-0.4, 0.4)), 0.04)
    for k, color in enumerate(spec["gems"]):
        gem(0.24 * s, mat("Gem", color, 0.0, 0.05, emit=0.6), ((k - (len(spec["gems"]) - 1) / 2) * 0.6 * s, -0.2 * D,
                                                                top + 0.25), (0.4, 0.3, k))
    # Pièces tombées devant
    for _ in range(spec["spill"]):
        coin((rnd.uniform(-1.2, 1.2) * W / 2, -D / 2 - rnd.uniform(0.2, 1.0), 0.04), (0, 0, rnd.uniform(0, 3)), 0.27 * s)
    for k in range(spec["bills"]):
        bill(Vector((rnd.uniform(-0.9, 0.9) * W / 2, -D / 2 - rnd.uniform(0.3, 0.9), 0.05 + k * 0.08)), rnd.uniform(-0.7, 0.7))
    return Vector((0, -0.35 * s, H * 0.8)), 4.0 * s + 0.7


def bill(at, yaw):
    paper = mat("Bill", srgb(110, 200, 110), 0.0, 0.7)
    band = mat("BillBand", srgb(250, 245, 230), 0.0, 0.6)
    box((1.0, 0.5, 0.12), paper, at, (0, 0, yaw), bevel=0.015)
    box((0.16, 0.52, 0.14), band, at, (0, 0, yaw), bevel=0.01)


def dumbbell(at, rot, m_plate, size=1.0):
    pivot = bpy.data.objects.new("Dumbbell", None)
    bpy.context.scene.collection.objects.link(pivot)
    parts = [cyl(0.12 * size, 2.0 * size, CHROME(), (0, 0, 0), (0, math.pi / 2, 0), 24, 0.01)]
    for sx in (-1, 1):
        parts.append(cyl(0.62 * size, 0.42 * size, m_plate, (sx * 0.72 * size, 0, 0), (0, math.pi / 2, 0), 6, 0.06))
        parts.append(cyl(0.48 * size, 0.2 * size, m_plate, (sx * 1.0 * size, 0, 0), (0, math.pi / 2, 0), 6, 0.05))
        parts.append(cyl(0.2 * size, 0.08 * size, CHROME(), (sx * 1.12 * size, 0, 0), (0, math.pi / 2, 0), 24, 0.01))
    for p in parts:
        p.parent = pivot
    pivot.location = at
    pivot.rotation_euler = rot
    made.append(pivot)
    return pivot


def barbell(at, m_plate):
    cyl(0.1, 6.4, CHROME(), at, (0, math.pi / 2, 0), 24, 0.01)
    for sx in (-1, 1):
        for k, (r, w) in enumerate(((1.25, 0.32), (1.05, 0.28), (0.85, 0.24))):
            cyl(r, w, m_plate, (at[0] + sx * (2.1 + k * 0.33), at[1], at[2]), (0, math.pi / 2, 0), 48, 0.05)
            torus(r * 0.75, 0.04, GOLD(), (at[0] + sx * (2.1 + k * 0.33) + sx * w / 2, at[1], at[2]), (0, math.pi / 2, 0))
        cyl(0.2, 0.3, CHROME(), (at[0] + sx * 3.1, at[1], at[2]), (0, math.pi / 2, 0), 24, 0.02)


def bolt_shape(scale=1.0):
    pts = [(0.35, 1.6), (-0.75, -0.1), (-0.05, -0.1), (-0.45, -1.6), (0.85, 0.35), (0.1, 0.35)]
    return [(x * scale, z * scale) for x, z in pts]


def bolt(at, scale, rot=(0, 0, 0)):
    yellow = mat("Bolt", srgb(255, 205, 20), 0.4, 0.25, emit=0.35)
    return prism(bolt_shape(scale), 0.42 * scale, yellow, at, rot, 0.06 * scale)


def flame(at, height, radius, rot=(0, 0, 0)):
    outer = mat("FlameOut", srgb(255, 100, 10), 0.0, 0.5, emit=1.6)
    inner = mat("FlameIn", srgb(255, 210, 60), 0.0, 0.5, emit=2.2)
    cone(radius, 0.0, height, outer, at, rot, 24)
    d = Matrix.Rotation(rot[0], 3, "X") @ Vector((0, 0, -0.15 * height))
    cone(radius * 0.6, 0.0, height * 0.75, inner, Vector(at) + d, rot, 24)


def rocket(at):
    body = mat("RocketBody", srgb(245, 245, 250), 0.1, 0.3, coat=0.6)
    red = mat("RocketRed", srgb(235, 60, 70), 0.1, 0.3, coat=0.6)
    glass = mat("Glass", srgb(90, 200, 255), 0.0, 0.05, emit=0.8)
    pivot = bpy.data.objects.new("Rocket", None)
    bpy.context.scene.collection.objects.link(pivot)
    parts = [lathe([(0.0, -1.5), (0.55, -1.45), (0.78, -0.8), (0.82, 0.3), (0.7, 1.0), (0.42, 1.6), (0.0, 2.1)], body)]
    parts.append(lathe([(0.0, 1.35), (0.55, 1.35), (0.42, 1.62), (0.0, 2.12)], red))
    parts.append(torus(0.32, 0.07, CHROME(), (0, -0.78, 0.45), (math.pi / 2, 0, 0)))
    parts.append(sphere(0.3, glass, (0, -0.68, 0.45), 3, (1, 0.4, 1)))
    for k in range(3):
        ang = k * 2 * math.pi / 3
        f = prism([(0, 0), (0.9, -0.5), (0.9, -1.0), (0, -0.4)], 0.12, red, (0, 0, -0.5), (0, 0, 0), 0.03)
        f.location = (math.cos(ang) * 0.7, math.sin(ang) * 0.7, -0.6)
        f.rotation_euler = (0, 0, ang)
        parts.append(f)
    parts.append(cyl(0.45, 0.3, CHROME(), (0, 0, -1.55), (0, 0, 0), 32, 0.03))
    for p in parts:
        p.parent = pivot
    pivot.location = at
    pivot.rotation_euler = (math.radians(-35), math.radians(-35), 0)
    made.append(pivot)
    bpy.context.view_layer.update()
    tail = pivot.matrix_world @ Vector((0, 0, -2.6))
    dirv = (pivot.matrix_world.to_3x3() @ Vector((0, 0, -1))).normalized()
    outer = mat("FlameOut", srgb(255, 100, 10), 0.0, 0.5, emit=1.6)
    inner = mat("FlameIn", srgb(255, 210, 60), 0.0, 0.5, emit=2.2)
    for m, r, h, off in ((outer, 0.5, 2.2, 0.0), (inner, 0.3, 1.5, -0.3)):
        bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=0.0, radius2=r, depth=h)
        o = bpy.context.object
        o.rotation_euler = dirv.to_track_quat("-Z", "Y").to_euler()
        o.location = tail + dirv * (off + 0.1)
        finish(o, m, 0)


def trophy(at):
    parts = []
    parts.append(lathe([(0.0, 0.0), (1.1, 0.0), (1.1, 0.25), (0.95, 0.35), (0.95, 0.55), (0.7, 0.65), (0.25, 0.8),
                        (0.18, 1.4), (0.3, 1.6), (0.25, 1.75), (0.0, 1.75)], GOLD_DARK(), at))
    cup = lathe([(0.0, 1.7), (0.35, 1.75), (0.8, 2.0), (1.1, 2.5), (1.25, 3.1), (1.32, 3.6), (1.42, 3.7), (1.2, 3.65),
                 (1.12, 3.15), (0.95, 2.6), (0.6, 2.2), (0.0, 2.05)], GOLD(), at)
    for sx in (-1, 1):
        torus(0.5, 0.11, GOLD(), (at[0] + sx * 1.3, at[1], at[2] + 2.85), (math.pi / 2, 0, 0))
    star = []
    for i in range(10):
        r = 0.55 if i % 2 == 0 else 0.24
        a = math.pi / 2 + i * math.pi / 5
        star.append((r * math.cos(a), r * math.sin(a)))
    red = mat("Ruby", srgb(230, 40, 70), 0.0, 0.1, emit=0.5)
    prism(star, 0.16, red, (at[0], at[1] - 1.15, at[2] + 2.75), (0.12, 0, 0), 0.04)
    box((1.6, 1.2, 0.5), mat("Plinth", srgb(45, 30, 70), 0.0, 0.4, coat=0.5), (at[0], at[1], at[2] - 0.25), bevel=0.08)
    # Couronne posée sur la coupe
    crown_pts = [(-0.8, 0), (-0.8, 0.5), (-0.55, 0.25), (-0.27, 0.75), (0, 0.35), (0.27, 0.75), (0.55, 0.25), (0.8, 0.5), (0.8, 0)]
    for k in range(4):
        ang = k * math.pi / 2
        p = prism(crown_pts, 0.08, GOLD(), (0, 0, 0), (0, 0, 0), 0.02)
        p.location = (at[0] + math.sin(ang) * 0.8, at[1] - math.cos(ang) * 0.8, at[2] + 3.72)
        p.rotation_euler = (0, 0, ang)
    return cup


def gift(at, size, color, ribbon):
    paper = mat("Paper", color, 0.0, 0.35, coat=0.7)
    rib = mat("Ribbon", ribbon, 0.6, 0.25)
    s = size
    box((s, s, s * 0.85), paper, (at[0], at[1], at[2] + s * 0.425), bevel=0.04)
    box((s * 1.04, s * 1.04, s * 0.18), paper, (at[0], at[1], at[2] + s * 0.86), bevel=0.04)
    box((s * 0.18, s * 1.06, s * 0.96), rib, (at[0], at[1], at[2] + s * 0.47), bevel=0.02)
    box((s * 1.06, s * 0.18, s * 0.96), rib, (at[0], at[1], at[2] + s * 0.47), bevel=0.02)
    for ang in (0.6, -0.6):
        t = torus(s * 0.2, s * 0.06, rib, (at[0] + math.sin(ang) * s * 0.18, at[1], at[2] + s * 1.05),
                  (0, ang + math.pi / 2, 0))
        t.scale = (1, 1, 0.6)


def aura_ring(at, radius, color, z=0.02):
    m = mat("Aura", color, 0.0, 0.5, emit=5)
    torus(radius, 0.05, m, (at[0], at[1], z))


# ------------------------------------------------------------------ icônes
CHESTS = [
    dict(scale=0.8, body=srgb(140, 88, 48), band=srgb(150, 155, 168), open=38, heap=7, overflow=0.15, coins=3, bars=0,
         gems=[], bills=1, spill=3),
    dict(scale=1.0, body=srgb(150, 70, 45), band=srgb(255, 200, 60), open=72, heap=14, overflow=0.4, coins=7, bars=2,
         gems=[srgb(70, 200, 255)], bills=3, spill=7),
    dict(scale=1.2, body=srgb(95, 45, 150), band=srgb(255, 215, 70), open=100, heap=24, overflow=0.75, coins=12, bars=3,
         gems=[srgb(255, 70, 110), srgb(70, 200, 255), srgb(90, 255, 140)], bills=5, spill=12),
]


def icon_cash(k):
    def build():
        return chest(CHESTS[k], 7 + k)
    return build


MOG_RED = lambda: mat("MogPlate", srgb(225, 50, 65), 0.2, 0.35, coat=0.6)
MOG_GLOW = srgb(255, 70, 90)


def icon_mog_small():
    dumbbell((0, 0, 0.7), (0, math.radians(-25), math.radians(25)), MOG_RED(), 1.1)
    return Vector((0, 0, 0.7)), 3.6


def icon_mog_medium():
    dumbbell((-0.2, -0.4, 1.0), (0, math.radians(40), math.radians(20)), MOG_RED(), 1.0)
    dumbbell((0.3, 0.6, 1.1), (0, math.radians(-40), math.radians(-10)), MOG_RED(), 1.0)
    for k in range(5):
        a = k * 2 * math.pi / 5
        gem(0.14, mat("Spark", MOG_GLOW, 0.0, 0.2, emit=2), (math.cos(a) * 1.8, math.sin(a) * 0.6, 1.0 + math.sin(a * 2) * 0.9))
    return Vector((0, 0, 1.0)), 4.4


def icon_mog_large():
    barbell((0, 0, 1.4), MOG_RED())
    for k in range(10):
        a = k * 2 * math.pi / 10
        gem(0.16, mat("Spark", MOG_GLOW, 0.0, 0.2, emit=2), (math.cos(a) * 3.6, 0.6, 1.5 + math.sin(a) * 1.9))
    dumbbell((-0.9, -1.3, 0.45), (0, 0, math.radians(20)), MOG_RED(), 0.7)
    dumbbell((1.0, -1.2, 0.45), (0, 0, math.radians(-25)), MOG_RED(), 0.7)
    return Vector((0, 0, 1.5)), 7.6


def icon_boost_short():
    bolt((0, 0, 1.6), 1.0, (0, 0, math.radians(-15)))
    for k in range(6):
        a = k * math.pi / 3
        gem(0.1, mat("Spark", srgb(255, 240, 120), 0.0, 0.2, emit=2), (math.cos(a) * 1.5, -0.3, 1.6 + math.sin(a) * 1.6))
    return Vector((0, 0, 1.6)), 4.0


def icon_boost_long():
    rocket((0.1, 0, 1.6))
    bolt((-1.45, -0.6, 2.7), 0.45, (0, 0, math.radians(-15)))
    bolt((1.5, -0.6, 0.6), 0.38, (0, 0, math.radians(-15)))
    return Vector((-0.3, 0, 0.6)), 7.6


def icon_boss_win():
    trophy(Vector((0, 0, 0.5)))
    for k in range(7):
        a = k * 2 * math.pi / 7
        gem(0.1, mat("Spark", srgb(255, 230, 120), 0.0, 0.2, emit=2), (math.cos(a) * 2.0, math.sin(a) * 0.5, 2.6 + math.sin(a) * 1.8))
    return Vector((0, 0, 2.3)), 5.6


def icon_starter():
    gift((0.2, 0.3, 0), 2.0, srgb(140, 70, 240), srgb(255, 205, 60))
    for k in range(9):
        a = k * 0.7
        coin((-1.4 + math.cos(a) * 0.4, -1.0 + math.sin(a) * 0.3, 0.04 + k * 0.075), (0, 0, a), 0.32)
    bolt((1.55, -1.0, 1.0), 0.48, (0, 0, math.radians(-15)))
    return Vector((0.1, 0, 1.1)), 4.6


ICONS = {
    "CashSmall": icon_cash(0),
    "CashMedium": icon_cash(1),
    "CashLarge": icon_cash(2),
    "MogSmall": icon_mog_small,
    "MogMedium": icon_mog_medium,
    "MogLarge": icon_mog_large,
    "MogBoostShort": icon_boost_short,
    "MogBoostLong": icon_boost_long,
    "BossWin": icon_boss_win,
    "StarterPack": icon_starter,
}

# ------------------------------------------------------------------ scène
scene = bpy.context.scene
for o in list(scene.objects):
    bpy.data.objects.remove(o, do_unlink=True)
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
for attr, val in (("use_gtao", True), ("use_shadows", True), ("use_raytracing", True)):
    try:
        setattr(scene.eevee, attr, val)
    except AttributeError:
        pass
scene.render.film_transparent = True
scene.render.resolution_x = px
scene.render.resolution_y = px
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.view_settings.exposure = -0.35
# Monde : dégradé chaud/froid pour que l'or ait des reflets
world = scene.world or bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
nt = world.node_tree
bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
grad = nt.nodes.new("ShaderNodeTexGradient")
coord = nt.nodes.new("ShaderNodeTexCoord")
mapping = nt.nodes.new("ShaderNodeMapping")
mapping.inputs["Rotation"].default_value = (0, math.pi / 2, 0)
ramp = nt.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].color = (0.05, 0.04, 0.1, 1)
ramp.color_ramp.elements[1].color = (1.6, 1.45, 1.3, 1)
nt.links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
nt.links.new(mapping.outputs[0], grad.inputs[0])
nt.links.new(grad.outputs[0], ramp.inputs[0])
nt.links.new(ramp.outputs[0], bg.inputs[0])
bg.inputs[1].default_value = 0.8

for name, loc, energy, size, color in (("Key", (-6, -8, 10), 1800, 5, (1, 0.95, 0.88)), ("Fill", (8, -6, 4), 500, 8, (0.8, 0.85, 1)),
                                       ("Rim", (0, 8, 7), 1600, 4, (1, 0.85, 1))):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.size = size
    ld.color = color
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    lo.rotation_euler = (Vector((0, 0, 1)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lo)

cam_data = bpy.data.cameras.new("IconCam")
cam_data.lens = 70
cam = bpy.data.objects.new("IconCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

wanted = [s for s in os.environ.get("MOG_ICONS", ",".join(ICONS)).split(",") if s]
for name in wanted:
    made.clear()
    result = ICONS[name]()
    target, span = result if isinstance(result, tuple) else (Vector((0, 0, 1)), 4.5)
    direction = Vector((0.55, -1, 0.55)).normalized()
    dist = span / (2 * math.tan(cam_data.angle / 2))
    cam.location = target + direction * dist
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("Icon render:", scene.render.filepath)
    for o in list(scene.objects):
        if o.type in ("MESH", "EMPTY"):
            bpy.data.objects.remove(o, do_unlink=True)
