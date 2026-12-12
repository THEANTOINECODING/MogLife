"""Icône et vignettes du jeu, version 3 : vraies scènes 3D façon cinéma (décor du jeu, lumières, brume, flou).

    blender -b assets/blender/wardrobe.blend --python tools/blender/render_page_scenes.py

Variables : MOG_SHOTS (plans séparés par des virgules, défaut : tous), MOG_PX (côté long, défaut 1920),
MOG_SAMPLES (défaut 160). Sortie : assets/export/page/raw/scene_<plan>.png (image complète, décor compris),
finie ensuite par tools/make_page_art.py (lumière, couleurs, effets). Les .blend ne sont jamais enregistrés.

Reprend les outils de render_page_art.py (corps du jeu posés, boss, barre géante) et y ajoute : décors du jeu
(Colisée, accessoires de la salle), jambes écartées, bouche qui crie, brume volumétrique, profondeur de champ.
"""
import os
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

# Corps des vignettes (D156) : peau bronzée et huilée, creux des muscles marqués
for _k, _v in (("MOG_OIL", "0.5"), ("MOG_CAVITY", "1"), ("MOG_SKIN_RGB", "214,140,96"), ("MOG_INTERP", "Linear")):
    os.environ.setdefault(_k, _v)
HERE = os.path.dirname(os.path.abspath(__file__))
if not os.path.exists(os.path.join(HERE, "render_page_art.py")):  # lancé par exec() depuis un autre script
    HERE = r"C:\Users\antoi\Documents\MogLife\tools\blender"
_shots = os.environ.get("MOG_SHOTS")
os.environ["MOG_SHOTS"] = ""  # on ne veut que les outils de render_page_art
exec(open(os.path.join(HERE, "render_page_art.py"), encoding="utf-8").read())
exec(open(os.path.join(HERE, "anatomy.py"), encoding="utf-8").read())
os.environ["MOG_SHOTS"] = _shots or ""

PX = int(os.environ.get("MOG_PX", "1920"))
BLEND = os.path.join(ROOT, "assets", "blender")
PROPS = os.path.join(BLEND, "props.blend")
ARENA = os.path.join(BLEND, "colosseum.blend")
DECOR = bpy.data.collections.new("Decor")  # sans contour d'encre
scene.collection.children.link(DECOR)


# ------------------------------------------------------------------------------------------------------- décor
def prop(path, name, pos=(0, 0, 0), rz=0.0, s=1.0):
    """Ajoute un objet d'un .blend du jeu, posé au sol en pos (centre du bas), tourné de rz degrés"""
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = [name]
    o = dst.objects[0]
    if o.data.users > 1:
        o.data = o.data.copy()
    DECOR.objects.link(o)
    o.hide_render = False
    o.hide_viewport = False
    o.parent = None
    o.location = (0, 0, 0)
    o.rotation_euler = (0, 0, 0)
    o.scale = (s, s, s)
    bpy.context.view_layer.update()
    lo, hi = bounds([o])
    o.location = -Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    bpy.context.view_layer.update()
    o.matrix_world = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(rz), 4, "Z") @ o.matrix_world
    return o


def emissive(name, color, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = color
    b.inputs["Emission Color"].default_value = color
    b.inputs["Emission Strength"].default_value = strength
    return m


def point(name, loc, energy, color, radius=0.5):
    ld = bpy.data.lights.new(name, "POINT")
    ld.energy = energy
    ld.color = color
    ld.shadow_soft_size = radius
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    scene.collection.objects.link(lo)
    return lo


def spot(name, loc, target, energy, color, angle=30, blend=0.5, radius=0.6):
    ld = bpy.data.lights.new(name, "SPOT")
    ld.energy = energy
    ld.color = color
    ld.spot_size = math.radians(angle)
    ld.spot_blend = blend
    ld.shadow_soft_size = radius
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lo)
    return lo


def flame_mesh(name, r, h):
    """Langue de feu : goutte pointue vers le haut"""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=1.0)
    for v in bm.verts:
        t = (v.co.z + 1) / 2  # 0 en bas, 1 en haut
        k = (1 - t) ** 0.9 if t > 0.45 else math.sin(math.acos(max(-1.0, min(1.0, v.co.z)))) / max(0.001, math.hypot(v.co.x, v.co.y) or 1)
        if t > 0.45:
            v.co.x *= k * 1.8
            v.co.y *= k * 1.8
        v.co.x *= r
        v.co.y *= r
        v.co.z = (v.co.z + 1) / 2 * h
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p_ in me.polygons:
        p_.use_smooth = True
    return me


def fire(pos, scale=1.0, seed=1):
    """Flamme de brasero : langues de feu (orange dehors, jaune au cœur) et une lumière orange"""
    import random
    rnd = random.Random(seed)
    outer = emissive("FireOuter", srgb(255, 100, 20), 30)
    mid = emissive("FireMid", srgb(255, 170, 50), 40)
    inner = emissive("FireInner", srgb(255, 235, 160), 60)
    for k in range(10):
        mat, r, h = ((outer, 0.45, 2.4), (mid, 0.35, 1.8), (inner, 0.25, 1.1))[0 if k < 5 else (1 if k < 8 else 2)]
        r *= scale * rnd.uniform(0.8, 1.15)
        h *= scale * rnd.uniform(0.75, 1.25)
        o = bpy.data.objects.new("Flame", flame_mesh("Flame", r, h))
        o.location = (pos[0] + rnd.uniform(-0.45, 0.45) * scale, pos[1] + rnd.uniform(-0.45, 0.45) * scale, pos[2] - 0.1)
        o.rotation_euler = (rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), 0)
        o.data.materials.append(mat)
        DECOR.objects.link(o)
    return point("FireLight", (pos[0], pos[1], pos[2] + 1.6 * scale), 2500 * scale, (1.0, 0.55, 0.2), 0.8)


def night_world(top, bottom, strength=1.0, haze=0.0):
    """Ciel de nuit en dégradé ; haze : densité de la brume où passent les faisceaux des projecteurs"""
    w = scene.world
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    grad = nt.nodes.new("ShaderNodeValToRGB")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    coord = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(coord.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], grad.inputs["Fac"])
    grad.color_ramp.elements[0].position = 0.45
    grad.color_ramp.elements[0].color = (*bottom, 1)
    grad.color_ramp.elements[1].position = 0.75
    grad.color_ramp.elements[1].color = (*top, 1)
    nt.links.new(grad.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    if haze > 0:
        vol = nt.nodes.new("ShaderNodeVolumePrincipled")
        vol.inputs["Density"].default_value = haze
        vol.inputs["Anisotropy"].default_value = 0.55
        nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])


def cinema(target, focus_dist, fstop, lens):
    cam_data.lens = lens
    cam_data.dof.use_dof = True
    cam_data.dof.focus_distance = focus_dist
    cam_data.dof.aperture_fstop = fstop
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()


def look_setup(samples=None):
    page_look(lines=True, thickness=float(os.environ.get("MOG_LINE", "2.2")))
    fs = bpy.context.view_layer.freestyle_settings
    ls = fs.linesets[0]
    ls.collection = DECOR  # pas de contour sur le décor ni le sol
    scene.render.film_transparent = False
    scene.cycles.samples = int(samples or os.environ.get("MOG_SAMPLES", "160"))
    scene.cycles.volume_step_rate = 4.0
    scene.cycles.max_bounces = 6
    scene.view_settings.exposure = float(os.environ.get("MOG_EXPOSURE", "-0.55"))
    scene.view_settings.view_transform = os.environ.get("MOG_VIEW", "Standard")
    scene.render.use_freestyle = os.environ.get("MOG_LINES", "0") == "1"  # v5 : contour net fait en 2D (masque)


def arena(floor_tint=None):
    """Arène du Colisée : sol à l'emblème, tribunes pleines en arc derrière, braseros"""
    made = [prop(ARENA, "Colosseum_Floor")]
    made.append(prop(ARENA, "Colosseum_StandsTribune", (0, 36, 0), 180))
    made.append(prop(ARENA, "Colosseum_Stands", (-34, 26, 0), 180 + 42))
    made.append(prop(ARENA, "Colosseum_StandsEntrance", (34, 26, 0), 180 - 42))
    made.append(prop(ARENA, "Colosseum_Stands", (-52, -2, 0), 180 + 80))
    made.append(prop(ARENA, "Colosseum_Stands", (52, -2, 0), 180 - 80))
    return made


def smooth(objs, angle=40):
    for o in objs:
        if o.type != "MESH":
            continue
        for p in o.data.polygons:
            p.use_smooth = True
        try:
            mod = o.modifiers.new("Smooth", "SMOOTH_BY_ANGLE")
            mod["Input_1"] = math.radians(angle)
        except Exception:  # noqa
            pass


# ---------------------------------------------------------------------------------------------- personnages
def spread_legs(objs, stage, origin, facing, degrees, scale=1.0):
    """Écarte les jambes (posture de force) autour des hanches ; les pieds restent à plat et au sol"""
    joints = SKELETONS[stage]["joints"]
    src_base = next(Vector(s.location) for n, s in SOURCES.items() if n.startswith(stage + "_"))
    place = Matrix.Translation(origin) @ Matrix.Rotation(math.radians(facing), 4, "Z") @ Matrix.Scale(scale, 4) @ Matrix.Translation(-src_base)

    def J(name):
        x, y, z = joints[name]
        return place @ Vector((src_base.x - x, src_base.y + z, src_base.z + y))

    axis = (Matrix.Rotation(math.radians(facing), 4, "Z") @ Vector((0, 1, 0)))
    drop = 0.0
    for side, sign in (("Right", 1), ("Left", -1)):
        hip, ankle = J(side + "Hip"), J(side + "Ankle")
        r = Matrix.Translation(hip) @ Matrix.Rotation(math.radians(sign * degrees), 4, axis) @ Matrix.Translation(-hip)
        new_ankle = r @ ankle
        drop = max(drop, new_ankle.z - ankle.z)
        foot = Matrix.Translation(new_ankle) @ Matrix.Rotation(math.radians(-sign * degrees), 4, axis) @ Matrix.Translation(-new_ankle) @ r
        for o in objs:
            part = part_of(o.name.split(".")[0], stage)
            if part in (side + "UpperLeg", side + "LowerLeg"):
                o.matrix_world = r @ o.matrix_world
            elif part == side + "Foot":
                o.matrix_world = foot @ o.matrix_world
    low = Matrix.Translation((0, 0, drop))
    for o in objs:
        o.matrix_world = low @ o.matrix_world


def flat(name, color, rough=0.55):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    return m


def shout(objs, forward, size=1.0, open_=0.6):
    """Remplace la bouche par une grande bouche ouverte qui crie (lèvre d'encre, dents, langue), collée au visage"""
    mouths = [o for o in objs if "Head_Mouth" in o.name]
    head = next(o for o in objs if o.name.split(".")[0].endswith("_Head"))
    lo, hi = bounds(mouths)
    width = max(hi.x - lo.x, hi.y - lo.y) * size
    center = (lo + hi) / 2 + Vector((0, 0, width * 0.12))
    for m in mouths:
        objs.remove(m)
        bpy.data.objects.remove(m, do_unlink=True)
    fwd = Vector(forward).normalized()
    right = fwd.cross(Vector((0, 0, 1))).normalized()
    up = right.cross(fwd).normalized()
    made = []

    def shape(name, w, h, top_curve, mat, offset, dy=0.0, bottom_round=True):
        bm = bmesh.new()
        pts = []
        n = 28
        for i in range(n + 1):  # bas arrondi (de droite à gauche)
            a = math.pi * i / n
            pts.append((math.cos(a) * w / 2, -math.sin(a) * h if bottom_round else -h))
        for i in range(1, n):  # haut légèrement bombé (de gauche à droite)
            t = -1 + 2 * i / n
            pts.append((t * w / 2, top_curve * (1 - t * t)))
        verts = [bm.verts.new((x, 0, y + dy)) for x, y in pts]
        bm.faces.new(verts)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        scene.collection.objects.link(o)
        basis = Matrix((right, -fwd, up)).transposed().to_4x4()
        o.matrix_world = Matrix.Translation(center + fwd * 0.6) @ basis
        o.data.materials.append(mat)
        sw = o.modifiers.new("Stick", "SHRINKWRAP")
        sw.target = head
        sw.wrap_method = "PROJECT"
        sw.use_negative_direction = True
        sw.use_positive_direction = True
        sw.use_project_y = True
        sw.offset = offset
        made.append(o)
        return o

    h = width * open_
    shape("MouthLip", width * 1.14, h * 1.12, width * 0.1, flat("Lip", srgb(29, 20, 48)), 0.012, dy=width * 0.04)
    shape("MouthInside", width, h, width * 0.06, flat("Inside", srgb(90, 14, 30)), 0.02)
    shape("MouthTeeth", width * 0.9, width * 0.13, width * 0.05, emissive("Teeth", srgb(255, 252, 240), 0.5), 0.028,
          dy=-width * 0.02, bottom_round=False)
    shape("MouthTongue", width * 0.6, h * 0.34, width * 0.05, flat("Tongue", srgb(235, 90, 110), 0.4), 0.026,
          dy=-h * 0.62)
    objs += made
    return made


def hero(stage, origin, facing, pose, items=(), expression="Determined", head=1.3, legs=0.0, mouth=True,
         left_pose=None, anat=None):
    objs = place_stage(stage, Vector(origin), facing=facing, pose=pose, items=items, expression=expression,
                       head_scale=head, left_pose=left_pose)
    bpy.context.view_layer.update()
    if anat is None:
        anat = stage == "GodMogger" and os.environ.get("MOG_ANATOMY", "1") == "1"
    if anat:
        anatomy(objs, stage)
        bpy.context.view_layer.update()
    if legs:
        spread_legs(objs, stage, Vector(origin), facing, legs)
        bpy.context.view_layer.update()
    if mouth:
        fwd = Matrix.Rotation(math.radians(facing), 4, "Z") @ Vector((0, -1, 0))
        shout(objs, fwd)
    sub = int(os.environ.get("MOG_SUBDIV", "1"))
    if sub:
        # Corps lissé (pas la tête ni le visage, qui sont collés dessus)
        for o in objs:
            n = o.name
            if o.type == "MESH" and not any(k in n for k in ("Anatomy", "Head", "Mouth", "Brow", "Eyes", "Hair", "Lip", "Teeth",
                                                                "Tongue", "Inside")):
                for p_ in o.data.polygons:
                    p_.use_smooth = True
                m = o.modifiers.new("Sub", "SUBSURF")
                m.levels = m.render_levels = sub
    return objs


# ---------------------------------------------------------------------------------------------------- plans
def finish(name, w, h):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.filepath = os.path.join(OUT, "scene_" + name + ".png")
    bpy.ops.render.render(write_still=True)
    print("Scene:", scene.render.filepath)
    if os.environ.get("MOG_MASK", "1") == "1":
        mask_pass(name)


def tag(objs, group):
    for o in objs:
        o["mask"] = group


def mask_pass(name):
    """Masque des personnages (blanc sur transparent), même cadrage et même flou : contour, aura et effets en 2D"""
    hidden = []
    for o in scene.objects:
        if o.hide_render:
            continue
        cols = set(o.users_collection)
        if o.type != "MESH" or DECOR in cols or NO_INK in cols:
            o.hide_render = True
            hidden.append(o)
    world, samples, transparent = scene.world, scene.cycles.samples, scene.render.film_transparent
    blank = bpy.data.worlds.new("MaskWorld")
    scene.world = blank
    white = bpy.data.materials.get("MaskWhite") or emissive("MaskWhite", (1, 1, 1, 1), 1.0)
    vl = bpy.context.view_layer
    vl.material_override = white
    scene.render.film_transparent = True
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    use_fs = scene.render.use_freestyle
    scene.render.use_freestyle = False
    scene.render.filepath = os.path.join(OUT, "scene_" + name + "_mask.png")
    bpy.ops.render.render(write_still=True)
    print("Mask:", scene.render.filepath)
    groups = sorted({o["mask"] for o in scene.objects if not o.hide_render and "mask" in o})
    for g in groups:
        others = [o for o in scene.objects if not o.hide_render and o.get("mask") != g]
        for o in others:
            o.hide_render = True
        scene.render.filepath = os.path.join(OUT, "scene_" + name + "_mask_" + g + ".png")
        bpy.ops.render.render(write_still=True)
        for o in others:
            o.hide_render = False
    vl.material_override = None
    scene.world, scene.cycles.samples, scene.render.film_transparent = world, samples, transparent
    scene.cycles.use_denoising = True
    scene.render.use_freestyle = use_fs
    for o in hidden:
        o.hide_render = False


def reset():
    for o in list(scene.objects):
        if o != cam and (o.name not in SOURCES):
            bpy.data.objects.remove(o, do_unlink=True)
    cam_data.dof.use_dof = False


def stage_lights(center, key_color=WARM, rim_a=MAGENTA, rim_b=CYAN, power=1.0):
    c = Vector(center)
    spot("Key", (c.x - 8, c.y - 14, c.z + 18), c, 90000 * power, key_color, 28, 0.6, 1.2)
    spot("RimA", (c.x - 14, c.y + 12, c.z + 10), c + Vector((0, 0, 2)), 60000 * power, rim_a, 30, 0.5, 0.8)
    spot("RimB", (c.x + 14, c.y + 12, c.z + 10), c + Vector((0, 0, 2)), 60000 * power, rim_b, 30, 0.5, 0.8)
    light("Fill", (c.x + 6, c.y - 16, c.z + 2), 3500 * power, 14, (1.0, 0.88, 0.75), c)


def shot_icon():
    """Icône : le GOD MOGGER crie en soulevant une barre géante dorée, au centre de l'arène la nuit"""
    reset()
    look_setup()
    night_world((0.02, 0.01, 0.06), (0.12, 0.04, 0.2), 1.0, haze=0.012)
    arena()
    for x in (-9, 9):
        prop(ARENA, "Colosseum_Brazier", (x, 7, 0))
        fire((x, 7, 3.7))
    objs = hero("GodMogger", (0, -4, 0), -10, "Press", HERO_ITEMS, "Determined", head=1.75, legs=10)
    r, l = hand_points(objs)
    barbell(r, l, 22, 0.26, [(2.6, 0.8), (2.2, 0.7), (1.8, 0.6)], 1.6, gold=True)
    stage_lights((0, -4, 7), power=1.3)
    spot("God", (0, -6, 30), (0, -4, 8), 55000, (1.0, 0.85, 0.55), 18, 0.4, 1.5)  # rayon d'en haut dans la brume
    cam.location = Vector((1.0, -13.2, 3.6))
    cinema((0, -4, 7.0), 9.2, 2.0, 24)
    side = int(PX * 0.6)
    finish("icon", side, side)


def shot_transform():
    """Vignette avant / après : le Normie plie sous une barre vide dans l'ombre froide ; le GOD MOGGER soulève la
    barre géante sous le projecteur doré. Même arène, deux lumières."""
    reset()
    look_setup()
    night_world((0.01, 0.01, 0.04), (0.06, 0.05, 0.14), 1.0, haze=0.01)
    arena()
    prop(ARENA, "Colosseum_Brazier", (12, 9, 0))
    fire((12, 9, 3.7))
    normie = hero("Normie", (-6.4, 0, 0), 22, "Struggle", (), "Nervous", head=1.45, legs=4, mouth=False)
    r, l = hand_points(normie)
    back = Vector((0, 1.0, 0.1))
    normie += barbell(r + back, l + back, 7, 0.1, [(0.75, 0.25)], 1.7)
    lean = rot_about(Vector((-6.4, 0, 0)), "Y", -9)
    for o in normie:
        o.matrix_world = lean @ o.matrix_world
    god = hero("GodMogger", (4.4, 0, 0), -18, "Press", HERO_ITEMS, "Determined", head=1.4, legs=10)
    r, l = hand_points(god)
    barbell(r, l, 21, 0.26, [(2.5, 0.8), (2.1, 0.7), (1.7, 0.6)], 1.5, gold=True)
    # Lumière froide et faible sur le Normie, projecteur doré sur le GOD MOGGER
    spot("Sad", (-8, -8, 16), (-6.4, 0, 3), 30000, (0.55, 0.65, 1.0), 26, 0.6, 1.0)
    light("SadFill", (-4, -14, 3), 300, 10, (0.5, 0.6, 1.0), (-6.4, 0, 3))
    stage_lights((4.4, 0, 6), WARM, GOLD, MAGENTA, 1.1)
    spot("God", (4.4, -1, 30), (4.4, 0, 6), 65000, (1.0, 0.85, 0.5), 20, 0.4, 1.5)
    cam.location = Vector((-0.6, -21.5, 3.0))
    cinema((-0.4, 0, 5.4), 21.5, 2.4, 30)
    finish("transform", PX, PX * 9 // 16)


def shot_versus(boss, boss_height, arms, boss_x, night, rim_boss, snow=False, boss_face=-30):
    """Vignette combat : face à face dans l'arène, les deux en double biceps, la foule floue derrière"""
    reset()
    look_setup()
    night_world(night[0], night[1], 1.0, haze=0.012)
    arena()
    for x in (-13, 13):
        prop(ARENA, "Colosseum_Brazier", (x, 9, 0))
        fire((x, 9, 3.7))
    hero("GodMogger", (-4.6, 0, 0), 32, "DoubleBiceps", HERO_ITEMS, "Determined", head=1.5, legs=10)
    b = place_boss(boss, Vector((boss_x, 0.4, 0)), facing=boss_face, height=boss_height)
    pose_boss(b, arms[0], arms[1], 0)
    smooth([o for o in b if o.type == "MESH"])
    stage_lights((0, 0, 6), WARM, MAGENTA, rim_boss, 1.2)
    spot("GodL", (-4.6, -1, 30), (-4.6, 0, 6), 35000, (1.0, 0.8, 0.9), 18, 0.4, 1.5)
    spot("GodR", (boss_x, -1, 30), (boss_x, 0, 6), 35000, rim_boss, 18, 0.4, 1.5)
    if snow:
        import random
        rnd = random.Random(3)
        snow_mat = emissive("Snow", (1, 1, 1, 1), 1.5)
        for _ in range(260):
            p = (rnd.uniform(-22, 22), rnd.uniform(-8, 24), rnd.uniform(0.5, 18))
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rnd.uniform(0.05, 0.12), location=p)
            s = bpy.context.active_object
            s.data.materials.append(snow_mat)
            for c in s.users_collection:
                c.objects.unlink(s)
            DECOR.objects.link(s)
    cam.location = Vector((0.3, -17.5, 2.3))
    cinema((0.3, 0, 5.4), 17.5, 2.4, 30)
    finish("versus_" + boss, PX, PX * 9 // 16)


# ------------------------------------------------------------------------------------- version 4 (D154)
# Quatre images très différentes, chacune dans un vrai lieu du jeu (couleurs et matières relevées dans Studio) :
# icône = Mur des Colosses en plein jour ; progression = garage de maman | Colosses au soleil ; Swole Santa = village
# de Noël la nuit, vu par-dessus l'épaule du joueur ; Dieu du Pump = Colisée au coucher du soleil, le boss qui flotte.
KITS = os.path.join(EXPORT, "props")
GAME = {  # matières du jeu (MapProps dans Studio)
    "Marble": srgb(240, 226, 196),
    "Gold": srgb(214, 164, 52),
    "GoldS": srgb(232, 182, 60),
    "Glow": srgb(255, 196, 70),
    "SeasonGlow": srgb(255, 198, 120),
    "Snow": srgb(242, 247, 255),
    "Ice": srgb(168, 214, 245),
    "Bulb1": srgb(255, 70, 70),
    "Bulb2": srgb(80, 230, 110),
    "Bulb3": srgb(255, 210, 60),
    "Bulb4": srgb(90, 170, 255),
}
_mats = {}


def game_mat(kind):
    if kind in _mats:
        return _mats[kind]
    if kind in ("Glow", "SeasonGlow") or kind.startswith("Bulb"):
        m = emissive(kind, GAME[kind], 6 if kind.startswith("Bulb") else 4)
    elif kind in ("Gold", "GoldS"):
        m = metal(kind, GAME[kind], 0.28, 1.0)
    elif kind == "Snow":
        m = flat(kind, GAME[kind], 0.7)
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Subsurface Weight"].default_value = 0.2
    elif kind == "Ice":
        m = flat(kind, GAME[kind], 0.08)
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Transmission Weight"].default_value = 0.5
    else:
        m = flat(kind, GAME[kind], 0.35)  # marbre poli
    _mats[kind] = m
    return m


def import_kit(fbx, palette=None):
    """Importe un FBX d'objets du jeu (tous dans le même repère) ; matières selon le suffixe, comme dans Studio"""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(KITS, fbx))
    kit = {}
    pal = bpy.data.images.load(os.path.join(KITS, palette)) if palette else None
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.type != "MESH":
            continue
        n = o.name.split(".")[0]
        suffix = n.split("_")[-1]
        kind = None
        if n.startswith("Colossus") or n.startswith("StatueWall"):
            kind = {"Gold": "Gold", "Glow": "Glow"}.get(suffix, "Marble")
        elif suffix in ("Snow", "Ice"):
            kind = suffix
        elif suffix == "Glow":
            kind = "SeasonGlow"
        elif suffix == "Gold":
            kind = "GoldS"
        elif suffix.startswith("Bulb"):
            kind = suffix
        if kind:
            o.data.materials.clear()
            o.data.materials.append(game_mat(kind))
        elif pal:
            for m in o.data.materials:
                if m:
                    textured(m, pal)
                    tex = next((x for x in m.node_tree.nodes if x.type == "TEX_IMAGE"), None)
                    if tex:
                        tex.image = pal
        for p_ in o.data.polygons:
            p_.use_smooth = False
        o.hide_render = True
        o.hide_viewport = True
        kit[n] = o
    return kit


def put(kit, names, pos, rz=0.0, s=1.0):
    """Copie un groupe de pièces (même repère) en pos, tourné de rz degrés, à l'échelle s"""
    m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(rz), 4, "Z") @ Matrix.Scale(s, 4)
    out = []
    for n in names:
        if n not in kit:
            continue
        o = kit[n].copy()
        DECOR.objects.link(o)
        o.hide_render = False
        o.hide_viewport = False
        o.matrix_world = m @ kit[n].matrix_world
        out.append(o)
    return out


def group(kit, base):
    return [n for n in kit if n == base or n.startswith(base + "_")]


def bottom_of(kit, base):
    lo, hi = bounds([kit[base]])
    return lo, hi


def sun(direction, strength, color, angle=2.0):
    ld = bpy.data.lights.new("Sun", "SUN")
    ld.energy = strength
    ld.color = color
    ld.angle = math.radians(angle)
    lo = bpy.data.objects.new("Sun", ld)
    lo.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lo)
    return lo


def sky(top, horizon, strength=1.0, haze=0.0):
    night_world(top, horizon, strength, haze)


def plane(size, z, color, rough=0.6, name="Ground"):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    g = bpy.context.active_object
    g.name = name
    g.data.materials.append(flat(name, color, rough))
    for c in g.users_collection:
        c.objects.unlink(g)
    DECOR.objects.link(g)
    return g


def colossi(kit, y, z=0.0, spacing=34.0, order=("Colossus_Torch", "Colossus_Flex", "Colossus_Atlas"), rz=float(os.environ.get("MOG_RZ", "0")),
            x0=0.0):
    """Mur des Colosses : modules de marbre et statues géantes (or, lueurs), face à la caméra"""
    made = []
    n = len(order)
    for k, name in enumerate(order):
        x = x0 + (k - (n - 1) / 2) * spacing
        made += put(kit, ["StatueWall_Module"], (x, y, z), rz)
        made += put(kit, group(kit, name), (x, y, z), rz)
        made += put(kit, ["StatueWall_Pier"], (x + spacing / 2, y, z), rz)
    return made


def clouds(n, seed, area, z):
    import random
    rnd = random.Random(seed)
    for _ in range(n):
        o = prop(PROPS, "Cloud", (rnd.uniform(*area[0]), rnd.uniform(*area[1]), z + rnd.uniform(-6, 8)),
                 rnd.uniform(0, 360), rnd.uniform(2.5, 4.5))
        o.data.materials.clear()
        o.data.materials.append(game_mat_cloud())


def game_mat_cloud():
    if "Cloud" not in _mats:
        m = flat("Cloud", srgb(255, 255, 255), 0.9)
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Subsurface Weight"].default_value = 0.5
        b.inputs["Emission Color"].default_value = (1, 0.97, 0.92, 1)
        b.inputs["Emission Strength"].default_value = 0.25
        _mats["Cloud"] = m
    return _mats["Cloud"]


def snowfall(n, seed, x, y, z):
    import random
    rnd = random.Random(seed)
    mat = emissive("Flake", (1, 1, 1, 1), 1.2)
    for _ in range(n):
        p = (rnd.uniform(*x), rnd.uniform(*y), rnd.uniform(*z))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rnd.uniform(0.05, 0.13), location=p)
        f = bpy.context.active_object
        f.data.materials.append(mat)
        for c in f.users_collection:
            c.objects.unlink(f)
        DECOR.objects.link(f)


def halo(center, radius, facing_dir):
    bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=radius * 0.07, location=center)
    t = bpy.context.active_object
    t.rotation_euler = Vector(facing_dir).to_track_quat("Z", "Y").to_euler()
    t.data.materials.append(emissive("Halo", srgb(255, 214, 90), 18))
    for c in t.users_collection:
        c.objects.unlink(t)
    DECOR.objects.link(t)
    return t


def day_look():
    look_setup()
    scene.view_settings.exposure = float(os.environ.get("MOG_EXPOSURE_DAY", "-0.5"))


def shot_icon4():
    """Icône : le GOD MOGGER crie en double biceps au pied des Colosses dorés, plein soleil, ciel bleu"""
    reset()
    day_look()
    sky((0.08, 0.28, 0.95), (0.55, 0.78, 1.0), 1.4)
    kit = import_kit("Props_StatueWall.fbx")
    plane(400, 0, srgb(214, 196, 168), 0.5)
    colossi(kit, 48, 0, 34, ("Colossus_Torch", "Colossus_Flex", "Colossus_Scepter"))
    clouds(7, 4, ((-70, 70), (90, 150)), 70)
    hero("GodMogger", (0, 0, 0), -8, "DoubleBiceps", HERO_ITEMS, "Determined", head=1.8, legs=12)
    sun((0.35, 0.8, -0.55), 2.6, (1.0, 0.93, 0.8), 3)
    light("Fill", (6, -14, 4), 2500, 14, (0.75, 0.85, 1.0), (0, 0, 6))
    light("RimL", (-9, 8, 10), 9000, 4, (1.0, 0.8, 0.45), (0, 0, 7))
    light("RimR", (9, 8, 10), 9000, 4, (1.0, 0.8, 0.45), (0, 0, 7))
    cam.location = Vector((0.8, -10.5, 2.2))
    cinema((0, 0, 7.4), 10.5, 4.0, 22)
    finish("icon4", int(PX * 0.6), int(PX * 0.6))


def shot_garage():
    """Moitié « avant » : le Normie peine dans le garage de maman (ampoule nue, poussière, bric-à-brac)"""
    reset()
    look_setup()
    sky((0.02, 0.03, 0.06), (0.05, 0.06, 0.1), 0.6, haze=0.03)
    shell = prop(PROPS, "Garage_Interior", (0, 6, 0), 0)
    for name, pos, rz in (("Garage_Workbench", (-8.5, 13, 0), 0), ("Garage_Fridge", (9.5, 12.5, 0), 0),
                          ("Garage_WashingMachine", (6, 13, 0), 0), ("Garage_BoxStack", (-10, 7, 0), 20),
                          ("Garage_Tire", (-4.5, 13.5, 0), 8), ("Garage_PizzaBoxes", (3, 3, 0), 30),
                          ("Garage_GasCan", (-9, 2, 0), 0), ("WatermelonDumbbell", (2.5, -1, 0), 70)):
        prop(PROPS, name, pos, rz)
    normie = hero("Normie", (-1.2, 0, 0), 14, "Struggle", (), "Nervous", head=1.5, legs=5, mouth=False)
    r, l = hand_points(normie)
    back = Vector((0, 1.0, 0.1))
    normie += barbell(r + back, l + back, 7, 0.1, [(0.75, 0.25)], 1.8)
    lean = rot_about(Vector((-1.2, 0, 0)), "Y", -10)
    for o in normie:
        o.matrix_world = lean @ o.matrix_world
    # Ampoule nue au plafond, lumière froide de la porte
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.35, location=(0.5, 3, 10.2))
    b = bpy.context.active_object
    b.data.materials.append(emissive("Bulb", srgb(255, 200, 120), 40))
    for c in b.users_collection:
        c.objects.unlink(b)
    DECOR.objects.link(b)
    point("BulbLight", (0.5, 3, 9.6), 2600, (1.0, 0.72, 0.42), 0.3)
    light("Door", (-2, -16, 7), 2200, 14, (0.55, 0.65, 1.0), (-1, 2, 3))
    cam.location = Vector((2.2, -13, 3.4))
    cinema((-1.0, 0, 4.6), 13.2, 2.8, 26)
    finish("garage", PX, PX * 9 // 16)


def shot_olympus():
    """Moitié « après » : le GOD MOGGER soulève la barre géante dorée devant les Colosses, au soleil"""
    reset()
    day_look()
    sky((0.1, 0.3, 0.95), (0.98, 0.82, 0.55), 1.5)
    kit = import_kit("Props_StatueWall.fbx")
    plane(400, 0, srgb(214, 196, 168), 0.5)
    colossi(kit, 42, 0, 34, ("Colossus_Atlas", "Colossus_Flex", "Colossus_Torch"), x0=6)
    clouds(6, 9, ((-60, 80), (80, 140)), 60)
    god = hero("GodMogger", (3.5, 0, 0), -14, "Press", HERO_ITEMS, "Determined", head=1.45, legs=12)
    r, l = hand_points(god)
    barbell(r, l, 21, 0.26, [(2.5, 0.8), (2.1, 0.7), (1.7, 0.6)], 1.5, gold=True)
    sun((-0.55, 0.6, -0.55), 3.0, (1.0, 0.88, 0.68), 3)
    light("Fill", (10, -14, 4), 2500, 14, (0.75, 0.85, 1.0), (3.5, 0, 6))
    light("Rim", (12, 10, 12), 12000, 5, (1.0, 0.75, 0.4), (3.5, 0, 7))
    cam.location = Vector((0.5, -19, 0.9))
    cinema((0.5, 0, 10.5), 19, 5.0, 16)
    scene.view_settings.exposure = -1.0
    finish("olympus", PX, PX * 9 // 16)


def shot_santa4():
    """Swole Santa : village de Noël la nuit ; le joueur de dos (double biceps de dos) face au boss géant"""
    reset()
    look_setup()
    sky((0.01, 0.02, 0.07), (0.06, 0.1, 0.22), 1.0, haze=0.006)
    kit = import_kit("Props_Season.fbx", "Season_Palette.png")
    put(kit, group(kit, "Season_Plaza"), (0, 6, 0))
    put(kit, group(kit, "Season_SantaStage"), (4, 22, 0), 180)
    put(kit, group(kit, "Season_GiantTree"), (-20, 40, 0))
    put(kit, group(kit, "Season_RinkTree"), (26, 30, 0))
    for name, pos, rz in (("Season_ChaletCocoa", (-24, 14, 0), 60), ("Season_ChaletCookies", (28, 12, 0), -60),
                          ("Season_PineC", (-36, 34, 0), 0), ("Season_PineA", (36, 42, 0), 0),
                          ("Season_PineB", (-14, 52, 0), 0), ("Season_PineB", (16, 56, 0), 40),
                          ("Season_Lantern", (-9, 8, 0), 0), ("Season_Lantern", (13, 9, 0), 0),
                          ("Season_GiftsA", (-6, 14, 0), 20), ("Season_GiftsB", (11, 16, 0), -30),
                          ("Season_Snowman", (-15, 18, 0), 30), ("Season_DriftA", (-12, 2, 0), 0),
                          ("Season_DriftB", (14, 0, 0), 40)):
        put(kit, group(kit, name), pos, rz)
    for pos in ((-9, 8, 8.6), (13, 9, 8.6)):
        point("Lantern", pos, 900, (1.0, 0.72, 0.4), 0.4)
    for pos in ((-24, 14, 4), (28, 12, 4)):
        point("Chalet", pos, 3000, (1.0, 0.6, 0.3), 1.0)
    plane(500, -0.05, srgb(236, 242, 252), 0.75, "SnowGround")
    hero("GodMogger", (-6.0, -3.5, 0), 205, "DoubleBiceps", HERO_ITEMS, "Determined", head=1.4, legs=14, mouth=False)
    b = place_boss("Santa", Vector((3.6, 9, 0)), facing=-22, height=13.5)
    pose_boss(b, 72, 120, 0)
    smooth([o for o in b if o.type == "MESH"])
    sun((0.4, 0.6, -0.7), 0.35, (0.55, 0.7, 1.0), 2)  # lune
    spot("SantaKey", (0, -6, 20), (4.2, 9, 7), 60000, (1.0, 0.82, 0.62), 30, 0.6, 1.2)
    spot("SantaRim", (12, 22, 14), (4.2, 9, 8), 50000, (0.5, 0.8, 1.0), 28, 0.5, 1.0)
    spot("HeroRim", (-16, 4, 10), (-6, -3.5, 6), 20000, (1.0, 0.45, 0.35), 30, 0.5, 1.0)
    spot("HeroRim2", (2, 6, 12), (-6, -3.5, 6), 12000, (1.0, 0.8, 0.5), 30, 0.5, 1.0)
    spot("HeroBack", (-8, -16, 12), (-6, -3.5, 6), 9000, (0.7, 0.8, 1.0), 30, 0.6, 1.0)
    snowfall(320, 5, (-26, 26), (-10, 30), (0.3, 22))
    cam.location = Vector((-3.0, -18.5, 4.2))
    cinema((2.2, 8, 8.2), 21, 3.2, 26)
    finish("santa4", PX, PX * 9 // 16)


def shot_pumpgod4():
    """Dieu du Pump : le Colisée au coucher du soleil, le boss géant flotte avec son halo derrière le joueur"""
    reset()
    look_setup()
    sky((0.45, 0.12, 0.35), (1.0, 0.5, 0.18), 2.2, haze=0.004)
    arena()
    for x in (-11, 11):
        prop(ARENA, "Colosseum_Brazier", (x, 4, 0))
        fire((x, 4, 3.7), 1.1, seed=int(x))
    hero("GodMogger", (-3.4, -5, 0), 10, "DoubleBiceps", HERO_ITEMS, "Determined", head=1.65, legs=14)
    b = place_boss("PumpGod", Vector((4.2, 11, 3.5)), facing=-14, height=17)
    pose_boss(b, 42, 96, 0)
    smooth([o for o in b if o.type == "MESH"])
    head = head_of(b) or Vector((0, 10, 18))
    halo(head + Vector((0, 1.6, 0.6)), 4.2, (0, -1, 0))
    sun((0.1, -0.9, -0.22), 3.2, (1.0, 0.55, 0.25), 4)  # soleil bas derrière le boss
    spot("HeroKey", (-9, -18, 10), (-3.4, -5, 6), 22000, (1.0, 0.85, 0.7), 30, 0.6, 1.2)
    light("HeroFill", (6, -16, 3), 2500, 14, (0.85, 0.7, 1.0), (-3.4, -5, 5))
    spot("BossUnder", (4, 1, 1), (4.2, 11, 14), 40000, (1.0, 0.6, 0.25), 40, 0.6, 1.0)
    spot("HeroRimL", (-14, 4, 10), (-3.4, -5, 7), 16000, (1.0, 0.55, 0.2), 28, 0.5, 1.0)
    spot("HeroRimR", (10, 4, 10), (-3.4, -5, 7), 16000, (0.95, 0.4, 0.8), 28, 0.5, 1.0)
    spot("BossKey", (-6, -6, 24), (4.2, 11, 14), 60000, (1.0, 0.8, 0.6), 30, 0.6, 1.2)
    cam.location = Vector((0.2, -18.5, 1.6))
    cinema((0.8, 2, 9.2), 13.5, 3.5, 22)
    finish("pumpgod4", PX, PX * 9 // 16)


# ------------------------------------------------------------------------------------- version 5 (D155)
# Personnages bien plus grands dans le cadre, vraie pose double biceps, peau sans grain, sans contour Freestyle
# (contour net, aura et effets ajoutés en 2D grâce au masque des personnages : make_page_art.py).
def village(kit):
    put(kit, group(kit, "Season_Plaza"), (0, 6, 0))
    put(kit, group(kit, "Season_SantaStage"), (6, 26, 0), 180)
    put(kit, group(kit, "Season_GiantTree"), (-14, 34, 0))
    for name, pos, rz in (("Season_ChaletCocoa", (-22, 16, 0), 60), ("Season_ChaletCookies", (24, 14, 0), -60),
                          ("Season_PineC", (-32, 30, 0), 0), ("Season_PineA", (32, 36, 0), 0),
                          ("Season_PineB", (-8, 46, 0), 0), ("Season_PineB", (18, 48, 0), 40),
                          ("Season_Lantern", (-10, 6, 0), 0), ("Season_Lantern", (12, 7, 0), 0),
                          ("Season_GiftsA", (-7, 10, 0), 20), ("Season_GiftsB", (10, 12, 0), -30),
                          ("Season_Snowman", (-15, 14, 0), 30), ("Season_Sleigh", (17, 20, 0), -50)):
        put(kit, group(kit, name), pos, rz)
    for pos in ((-10, 6, 8.6), (12, 7, 8.6)):
        point("Lantern", pos, 900, (1.0, 0.72, 0.4), 0.4)
    for pos in ((-22, 16, 4), (24, 14, 4)):
        point("Chalet", pos, 3000, (1.0, 0.6, 0.3), 1.0)
    plane(500, -0.05, srgb(236, 242, 252), 0.75, "SnowGround")


def shot_icon5():
    """Icône : gros plan du GOD MOGGER qui crie en double biceps, les Colosses dorés flous derrière, plein soleil"""
    reset()
    day_look()
    sky((0.06, 0.24, 0.92), (0.5, 0.75, 1.0), 0.9)
    kit = import_kit("Props_StatueWall.fbx")
    plane(400, 0, srgb(214, 196, 168), 0.5)
    colossi(kit, 40, 0, 34, ("Colossus_Torch", "Colossus_Flex", "Colossus_Scepter"))
    hero("GodMogger", (0, 0, 0), -8, "Biceps", HERO_ITEMS, "Determined", head=1.55, legs=8, mouth=False)
    sun((0.3, -0.55, -0.75), 3.0, (1.0, 0.85, 0.6), 3)  # contre-jour : les Colosses dans l'ombre bleue
    spot("Key", (-5, -12, 12), (0, 0, 7), 26000, (1.0, 0.92, 0.82), 30, 0.7, 1.5)
    light("Fill", (6, -10, 4), 1500, 10, (0.75, 0.85, 1.0), (0, 0, 7))
    spot("RimL", (-8, 7, 10), (0, 0, 7), 40000, (1.0, 0.78, 0.35), 25, 0.5, 0.6)
    spot("RimR", (8, 7, 10), (0, 0, 7), 40000, (1.0, 0.78, 0.35), 25, 0.5, 0.6)
    cam.location = Vector((0.5, -7.8, 5.4))
    cinema((0, 0, 7.7), 8.0, 2.2, 28)
    scene.view_settings.exposure = -0.85
    finish("icon5", int(PX * 0.6), int(PX * 0.6))


def shot_garage5():
    """Avant : le Normie, minuscule et en sueur, écrasé par une barre dans le garage de maman"""
    reset()
    look_setup()
    sky((0.02, 0.03, 0.06), (0.05, 0.06, 0.1), 0.6, haze=0.03)
    prop(PROPS, "Garage_Interior", (0, 6, 0), 0)
    for name, pos, rz in (("Garage_Workbench", (-8.5, 13, 0), 0), ("Garage_Fridge", (6.5, 12.5, 0), 0),
                          ("Garage_WashingMachine", (3.5, 13, 0), 0), ("Garage_BoxStack", (-9, 7, 0), 20),
                          ("Garage_Tire", (-4.5, 13.5, 0), 8), ("Garage_PizzaBoxes", (3, 2, 0), 30),
                          ("WatermelonDumbbell", (-4, -1, 0), 70)):
        prop(PROPS, name, pos, rz)
    normie = hero("Normie", (0, 0, 0), 10, "Struggle", (), "Nervous", head=1.35, legs=5, mouth=False)
    r, l = hand_points(normie)
    back = Vector((0, 0.9, 0.1))
    normie += barbell(r + back, l + back, 6.2, 0.1, [(0.95, 0.3), (0.8, 0.25)], 1.1)
    lean = rot_about(Vector((0, 0, 0)), "Y", -10)
    for o in normie:
        o.matrix_world = lean @ o.matrix_world
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.35, location=(0.5, 3, 10.2))
    b = bpy.context.active_object
    b.data.materials.append(emissive("Bulb", srgb(255, 200, 120), 40))
    for c in b.users_collection:
        c.objects.unlink(b)
    DECOR.objects.link(b)
    point("BulbLight", (0.5, 3, 9.6), 2600, (1.0, 0.72, 0.42), 0.3)
    light("Door", (-2, -16, 7), 2200, 14, (0.55, 0.65, 1.0), (0, 2, 3))
    spot("Rim", (4, 8, 9), (0, 0, 4), 9000, (0.6, 0.75, 1.0), 30, 0.5, 0.8)
    cam.location = Vector((0.6, -11.5, 3.4))
    cinema((0, 0, 3.9), 11.5, 3.2, 26)
    finish("garage5", PX, PX * 9 // 16)


def shot_olympus5():
    """Après : le GOD MOGGER soulève la barre géante dorée au pied des Colosses, contre-plongée, plein soleil"""
    reset()
    day_look()
    sky((0.1, 0.3, 0.95), (0.98, 0.82, 0.55), 0.75)
    kit = import_kit("Props_StatueWall.fbx")
    plane(400, 0, srgb(214, 196, 168), 0.5)
    colossi(kit, 36, 0, 34, ("Colossus_Atlas", "Colossus_Flex", "Colossus_Torch"))
    god = hero("GodMogger", (0, 0, 0), -10, "Press", HERO_ITEMS, "Determined", head=1.55, legs=12, mouth=False)
    r, l = hand_points(god)
    barbell(r, l, 15, 0.22, [(2.2, 0.7), (1.85, 0.6), (1.5, 0.5)], 1.2, gold=True)
    sun((-0.3, -0.55, -0.75), 3.2, (1.0, 0.85, 0.6), 3)
    spot("Key", (-5, -12, 10), (0, 0, 7), 22000, (1.0, 0.92, 0.82), 30, 0.7, 1.5)
    spot("RimL", (-9, 8, 10), (0, 0, 8), 36000, (1.0, 0.75, 0.35), 25, 0.5, 0.6)
    spot("RimR", (9, 8, 10), (0, 0, 8), 36000, (1.0, 0.75, 0.35), 25, 0.5, 0.6)
    cam.location = Vector((0.4, -13.5, 1.6))
    cinema((0, 0, 8.6), 13.5, 3.0, 22)
    scene.view_settings.exposure = -0.7
    finish("olympus5", PX, PX * 9 // 16)


def shot_santa5():
    """Swole Santa : face-à-face de trois quarts dans le village de Noël la nuit ; Santa géant, les deux crient"""
    reset()
    look_setup()
    sky((0.01, 0.02, 0.07), (0.06, 0.1, 0.22), 1.0, haze=0.006)
    village(import_kit("Props_Season.fbx", "Season_Palette.png"))
    hero("GodMogger", (-4.6, -1.5, 0), 34, "Biceps", HERO_ITEMS, "Determined", head=1.55, legs=10, mouth=False)
    b = place_boss("Santa", Vector((4.4, 2.5, 0)), facing=-30, height=13.5)
    tag(b, "boss")
    pose_boss(b, 72, 120, 0)
    smooth([o for o in b if o.type == "MESH"])
    sun((0.4, 0.6, -0.7), 0.3, (0.55, 0.7, 1.0), 2)
    spot("SantaKey", (8, -14, 16), (4.4, 2.5, 8), 40000, (1.0, 0.85, 0.7), 30, 0.7, 1.4)
    spot("SantaRim", (12, 14, 12), (4.4, 2.5, 8), 45000, (1.0, 0.3, 0.25), 28, 0.5, 0.8)
    spot("HeroKey", (-9, -14, 12), (-4.6, -1.5, 6), 24000, (0.85, 0.92, 1.0), 30, 0.7, 1.4)
    spot("HeroRim", (-14, 8, 10), (-4.6, -1.5, 6), 30000, (0.3, 1.0, 0.5), 28, 0.5, 0.8)
    spot("Mid", (0, 10, 14), (0, 0, 6), 25000, (0.6, 0.8, 1.0), 30, 0.5, 0.8)
    light("LowFill", (0, -12, 2), 3000, 12, (0.85, 0.88, 1.0), (0, 0, 4))
    light("SantaFill", (12, -8, 6), 2500, 10, (1.0, 0.85, 0.75), (4.4, 2.5, 8))
    snowfall(320, 5, (-26, 26), (-6, 30), (0.3, 22))
    cam.location = Vector((0, -18.5, 3.0))
    cinema((0, 1, 7.6), 19, 3.0, 26)
    finish("santa5", PX, PX * 9 // 16)


def shot_pumpgod5():
    """Dieu du Pump : Colisée au crépuscule, le boss géant flotte avec son halo, le joueur au premier plan"""
    reset()
    look_setup()
    sky((0.45, 0.12, 0.35), (1.0, 0.5, 0.18), 2.2, haze=0.004)
    arena()
    for x in (-11, 11):
        prop(ARENA, "Colosseum_Brazier", (x, 4, 0))
        fire((x, 4, 3.7), 1.1, seed=int(x))
    hero("GodMogger", (-3.6, -6.5, 0), 14, "Biceps", HERO_ITEMS, "Determined", head=1.55, legs=12, mouth=False)
    b = place_boss("PumpGod", Vector((4.2, 9, 3.5)), facing=-16, height=17)
    tag(b, "boss")
    pose_boss(b, 42, 96, 0)
    smooth([o for o in b if o.type == "MESH"])
    head = head_of(b) or Vector((4.2, 9, 18))
    halo(head + Vector((0, 1.6, 0.6)), 4.2, (0, -1, 0))
    sun((0.1, -0.9, -0.22), 3.2, (1.0, 0.55, 0.25), 4)
    spot("HeroKey", (-9, -19, 10), (-3.6, -6.5, 6), 22000, (1.0, 0.88, 0.75), 30, 0.6, 1.2)
    spot("HeroRimL", (-14, 2, 10), (-3.6, -6.5, 7), 26000, (1.0, 0.55, 0.2), 28, 0.5, 1.0)
    spot("HeroRimR", (8, 2, 10), (-3.6, -6.5, 7), 26000, (0.95, 0.4, 0.8), 28, 0.5, 1.0)
    spot("BossUnder", (4, 1, 1), (4.2, 9, 14), 40000, (1.0, 0.6, 0.25), 40, 0.6, 1.0)
    spot("BossKey", (-6, -8, 24), (4.2, 9, 14), 55000, (1.0, 0.8, 0.6), 30, 0.6, 1.2)
    cam.location = Vector((0.0, -18.5, 1.6))
    cinema((0.8, 0, 9.0), 12.5, 3.2, 22)
    finish("pumpgod5", PX, PX * 9 // 16)


# ------------------------------------------------------------------------------------- version 6 (D156)
# D'après les vignettes de musculation qui marchent sur Roblox : un seul message par image, fonds clairs et
# lumineux, corps bronzés et huilés aux muscles bien dessinés, personnages énormes dans le cadre.
def shot_icon6():
    """Icône : gros plan du GOD MOGGER qui crie en double biceps devant les Colosses dorés, ciel bleu"""
    reset()
    day_look()
    sky((0.05, 0.3, 1.0), (0.55, 0.8, 1.0), 1.0)
    kit = import_kit("Props_StatueWall.fbx")
    plane(400, 0, srgb(214, 196, 168), 0.5)
    colossi(kit, 85, 0, 34, ("Colossus_Torch", "Colossus_Flex", "Colossus_Scepter"))
    hero("GodMogger", (0, 0, 0), -12, "Biceps", HERO_ITEMS, "Determined", head=1.5, legs=8)
    sun((0.45, 0.75, -0.5), 2.6, (1.0, 0.9, 0.75), 3)
    spot("Key", (-7, -11, 13), (0, 0, 7.5), 22000, (1.0, 0.94, 0.86), 30, 0.25, 0.5)
    light("Fill", (7, -10, 5), 1200, 10, (0.75, 0.85, 1.0), (0, 0, 7))
    spot("RimL", (-9, 7, 10), (0, 0, 7.5), 50000, (0.7, 0.85, 1.0), 30, 0.2, 0.3)
    spot("RimR", (9, 7, 10), (0, 0, 7.5), 50000, (1.0, 0.8, 0.45), 30, 0.2, 0.3)
    cam.location = Vector((1.6, -12.5, 7.2))
    cinema((0, 0, 7.9), 12.6, 2.8, 42)
    scene.view_settings.exposure = -0.95
    finish("icon6", int(PX * 0.6), int(PX * 0.6))


def shot_before6():
    """Jour 1 : le Normie tente une double biceps dans le garage de maman, sous l'ampoule (même cadrage qu'après)"""
    reset()
    look_setup()
    sky((0.02, 0.03, 0.06), (0.05, 0.06, 0.1), 0.6, haze=0.02)
    prop(PROPS, "Garage_Interior", (0, 6, 0), 0)
    for name, pos, rz in (("Garage_Workbench", (-8.5, 13, 0), 0), ("Garage_Fridge", (6.5, 12.5, 0), 0),
                          ("Garage_WashingMachine", (3.5, 13, 0), 0), ("Garage_BoxStack", (-9, 7, 0), 20),
                          ("Garage_Tire", (-4.5, 13.5, 0), 8), ("WatermelonDumbbell", (-3.5, 2.5, 0), 70)):
        prop(PROPS, name, pos, rz)
    hero("Normie", (0, 0, 0), 8, "Biceps", (), "Nervous", head=1.3, legs=3, mouth=False)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.35, location=(0.5, 3, 10.2))
    b = bpy.context.active_object
    b.data.materials.append(emissive("Bulb", srgb(255, 200, 120), 40))
    for c in b.users_collection:
        c.objects.unlink(b)
    DECOR.objects.link(b)
    point("BulbLight", (0.5, 3, 9.6), 2600, (1.0, 0.72, 0.42), 0.3)
    spot("Key", (-5, -10, 10), (0, 0, 5), 9000, (0.85, 0.9, 1.0), 30, 0.4, 0.6)
    spot("Rim", (5, 7, 9), (0, 0, 5), 12000, (0.6, 0.75, 1.0), 30, 0.3, 0.5)
    cam.location = Vector((0.5, -7.0, 6.4))
    cinema((0, 0, 5.2), 7.0, 2.4, 28)
    finish("before6", PX, PX * 9 // 16)


def shot_after6():
    """Jour 200 : la même double biceps, version GOD MOGGER, au pied des Colosses en plein soleil"""
    reset()
    day_look()
    sky((0.05, 0.3, 1.0), (0.98, 0.82, 0.55), 1.0)
    kit = import_kit("Props_StatueWall.fbx")
    plane(400, 0, srgb(214, 196, 168), 0.5)
    colossi(kit, 80, 0, 34, ("Colossus_Atlas", "Colossus_Flex", "Colossus_Torch"))
    hero("GodMogger", (0, 0, 0), -8, "Biceps", HERO_ITEMS, "Determined", head=1.5, legs=10)
    sun((0.45, 0.75, -0.5), 2.6, (1.0, 0.9, 0.75), 3)
    spot("Key", (-7, -11, 13), (0, 0, 7), 22000, (1.0, 0.94, 0.86), 30, 0.25, 0.5)
    spot("RimL", (-9, 7, 10), (0, 0, 7), 50000, (0.7, 0.85, 1.0), 30, 0.2, 0.3)
    spot("RimR", (9, 7, 10), (0, 0, 7), 50000, (1.0, 0.8, 0.45), 30, 0.2, 0.3)
    cam.location = Vector((0.6, -19, 6.2))
    cinema((0, 0, 8.6), 19, 3.5, 36)
    scene.view_settings.exposure = -0.95
    finish("after6", PX, PX * 9 // 16)


def shot_santa6():
    """Swole Santa : face-à-face en double biceps dans le village de Noël enneigé, en plein jour"""
    reset()
    day_look()
    sky((0.1, 0.4, 1.0), (0.8, 0.9, 1.0), 1.0)
    village(import_kit("Props_Season.fbx", "Season_Palette.png"))
    hero("GodMogger", (-4.8, -1.5, 0), 36, "Biceps", HERO_ITEMS, "Determined", head=1.35, legs=10)
    b = place_boss("Santa", Vector((4.4, 2.5, 0)), facing=-30, height=13.5)
    tag(b, "boss")
    pose_boss(b, 72, 120, 0)
    smooth([o for o in b if o.type == "MESH"])
    sun((0.35, 0.8, -0.5), 2.8, (1.0, 0.95, 0.85), 3)
    spot("HeroKey", (-10, -12, 12), (-4.8, -1.5, 7), 20000, (1.0, 0.95, 0.88), 30, 0.25, 0.5)
    spot("SantaKey", (9, -12, 14), (4.4, 2.5, 8), 26000, (1.0, 0.92, 0.85), 30, 0.3, 0.6)
    spot("RimL", (-14, 8, 10), (-4.8, -1.5, 7), 40000, (0.6, 0.85, 1.0), 30, 0.2, 0.3)
    spot("RimR", (14, 12, 12), (4.4, 2.5, 8), 40000, (1.0, 0.7, 0.6), 30, 0.2, 0.3)
    snowfall(260, 5, (-26, 26), (-6, 30), (0.3, 22))
    cam.location = Vector((0, -18.5, 3.2))
    cinema((0, 1, 7.6), 19, 3.0, 26)
    scene.view_settings.exposure = -0.95
    finish("santa6", PX, PX * 9 // 16)


def shot_pumpgod6():
    """Dieu du Pump : Colisée au coucher du soleil, le boss géant flotte avec son halo derrière le joueur"""
    reset()
    look_setup()
    sky((0.35, 0.2, 0.7), (1.0, 0.6, 0.25), 2.4, haze=0.003)
    arena()
    for x in (-11, 11):
        prop(ARENA, "Colosseum_Brazier", (x, 4, 0))
        fire((x, 4, 3.7), 1.1, seed=int(x))
    hero("GodMogger", (-3.8, -6.5, 0), 16, "Biceps", HERO_ITEMS, "Determined", head=1.35, legs=12)
    b = place_boss("PumpGod", Vector((4.2, 9, 3.5)), facing=-16, height=17)
    tag(b, "boss")
    pose_boss(b, 42, 96, 0)
    smooth([o for o in b if o.type == "MESH"])
    head = head_of(b) or Vector((4.2, 9, 18))
    halo(head + Vector((0, 1.6, 0.6)), 4.2, (0, -1, 0))
    sun((0.1, -0.9, -0.3), 3.0, (1.0, 0.6, 0.3), 4)
    spot("HeroKey", (-10, -18, 12), (-3.8, -6.5, 7), 26000, (1.0, 0.9, 0.78), 30, 0.25, 0.5)
    light("HeroFill", (6, -16, 4), 1500, 12, (0.85, 0.75, 1.0), (-3.8, -6.5, 6))
    spot("HeroRimL", (-14, 2, 10), (-3.8, -6.5, 7), 40000, (1.0, 0.6, 0.25), 28, 0.2, 0.3)
    spot("HeroRimR", (8, 2, 10), (-3.8, -6.5, 7), 30000, (0.9, 0.5, 1.0), 28, 0.2, 0.3)
    spot("BossUnder", (4, 1, 1), (4.2, 9, 14), 40000, (1.0, 0.6, 0.25), 40, 0.6, 1.0)
    spot("BossKey", (-6, -8, 24), (4.2, 9, 14), 60000, (1.0, 0.85, 0.65), 30, 0.6, 1.2)
    cam.location = Vector((0.0, -19, 2.0))
    cinema((0.8, 0, 9.0), 12.8, 3.2, 22)
    scene.view_settings.exposure = -0.8
    finish("pumpgod6", PX, PX * 9 // 16)


SHOTS = {
    "icon": shot_icon,
    "transform": shot_transform,
    "versus_Santa": lambda: shot_versus("Santa", 9.4, (72, 120), 4.8, ((0.01, 0.02, 0.06), (0.05, 0.12, 0.16)),
                                        (0.5, 1.0, 0.6), snow=True),
    "versus_PumpGod": lambda: shot_versus("PumpGod", 9.4, (42, 96), 5.4, ((0.03, 0.01, 0.04), (0.3, 0.08, 0.05)),
                                          (0.4, 0.8, 1.0)),
    "icon4": shot_icon4,
    "garage": shot_garage,
    "olympus": shot_olympus,
    "santa4": shot_santa4,
    "pumpgod4": shot_pumpgod4,
    "icon5": shot_icon5,
    "garage5": shot_garage5,
    "olympus5": shot_olympus5,
    "santa5": shot_santa5,
    "pumpgod5": shot_pumpgod5,
    "icon6": shot_icon6,
    "before6": shot_before6,
    "after6": shot_after6,
    "santa6": shot_santa6,
    "pumpgod6": shot_pumpgod6,
}
V4 = "icon5,garage5,olympus5,santa5,pumpgod5"

for shot in [s for s in (os.environ.get("MOG_SHOTS") or V4).split(",") if s and s != "none"]:
    SHOTS[shot]()
