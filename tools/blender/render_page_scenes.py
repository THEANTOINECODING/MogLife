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

HERE = os.path.dirname(os.path.abspath(__file__))
_shots = os.environ.get("MOG_SHOTS")
os.environ["MOG_SHOTS"] = ""  # on ne veut que les outils de render_page_art
exec(open(os.path.join(HERE, "render_page_art.py"), encoding="utf-8").read())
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
    shape("MouthTeeth", width * 0.9, width * 0.13, width * 0.05, flat("Teeth", srgb(255, 252, 240), 0.3), 0.028,
          dy=-width * 0.02, bottom_round=False)
    shape("MouthTongue", width * 0.6, h * 0.34, width * 0.05, flat("Tongue", srgb(235, 90, 110), 0.4), 0.026,
          dy=-h * 0.62)
    objs += made
    return made


def hero(stage, origin, facing, pose, items=(), expression="Determined", head=1.3, legs=0.0, mouth=True,
         left_pose=None):
    objs = place_stage(stage, Vector(origin), facing=facing, pose=pose, items=items, expression=expression,
                       head_scale=head, left_pose=left_pose)
    bpy.context.view_layer.update()
    if legs:
        spread_legs(objs, stage, Vector(origin), facing, legs)
        bpy.context.view_layer.update()
    if mouth:
        fwd = Matrix.Rotation(math.radians(facing), 4, "Z") @ Vector((0, -1, 0))
        shout(objs, fwd)
    return objs


# ---------------------------------------------------------------------------------------------------- plans
def finish(name, w, h):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.filepath = os.path.join(OUT, "scene_" + name + ".png")
    bpy.ops.render.render(write_still=True)
    print("Scene:", scene.render.filepath)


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


SHOTS = {
    "icon": shot_icon,
    "transform": shot_transform,
    "versus_Santa": lambda: shot_versus("Santa", 9.4, (72, 120), 4.8, ((0.01, 0.02, 0.06), (0.05, 0.12, 0.16)),
                                        (0.5, 1.0, 0.6), snow=True),
    "versus_PumpGod": lambda: shot_versus("PumpGod", 9.4, (42, 96), 5.4, ((0.03, 0.01, 0.04), (0.3, 0.08, 0.05)),
                                          (0.4, 0.8, 1.0)),
}

for shot in [s for s in (os.environ.get("MOG_SHOTS") or ",".join(SHOTS)).split(",") if s]:
    SHOTS[shot]()
