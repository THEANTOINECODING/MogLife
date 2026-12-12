# Vidéo de la page du jeu (D159) : les mêmes scènes que l'icône et les vignettes v7 (render_page_scenes.py), filmées
# en mouvement. Pour chaque plan : la caméra bouge (travelling, orbite, grue), les personnages vivent (le Normie tremble
# sous la barre, le GOD MOGGER se gonfle, le Dieu du Pump flotte), la neige tombe, le feu vacille. Chaque image a son
# masque des personnages (comme les vignettes) : contour d'encre, auras et effets sont ajoutés en 2D par
# tools/make_page_video.py, puis ffmpeg assemble la vidéo.
#
#   blender -b assets/blender/wardrobe.blend --python tools/blender/render_page_video.py
#
# Variables : MOG_VSHOTS (plans, dans l'ordre), MOG_VW / MOG_VH (taille), MOG_VSAMPLES, MOG_VSTEP (1 image sur N, pour
# un aperçu rapide), MOG_FPS.
import math
import os

os.environ["MOG_SHOTS"] = "none"
HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else ""
if not os.path.exists(os.path.join(HERE, "render_page_scenes.py")):
    HERE = r"C:\Users\antoi\Documents\MogLife\tools\blender"
exec(open(os.path.join(HERE, "render_page_scenes.py"), encoding="utf-8").read())

FPS = int(os.environ.get("MOG_FPS", "24"))
VW = int(os.environ.get("MOG_VW", "1920"))
VH = int(os.environ.get("MOG_VH", "1080"))
VSAMPLES = int(os.environ.get("MOG_VSAMPLES", "20"))
VSTEP = int(os.environ.get("MOG_VSTEP", "1"))
VOUT = os.path.join(OUT, "video")


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def ease_out(t):
    t = max(0.0, min(1.0, t))
    return 1 - (1 - t) ** 3


def noise(t, seed):
    """Bruit doux (somme de sinus) entre -1 et 1"""
    return (math.sin(t * 13.1 + seed) * 0.5 + math.sin(t * 29.7 + seed * 2.3) * 0.3 + math.sin(t * 57.3 + seed * 4.1) * 0.2)


# Mouvements par plan : durée (s), point visé, et à t (0 → 1) : orbite (degrés autour du point visé), travelling (studs
# vers le point visé), grue (studs), et l'animation des personnages
PLAN = {
    "garage5": dict(seconds=4.0, target=(0, 0, 4.3), orbit=(-7, 5), dolly=(-1.8, 1.4), lift=(0.2, -0.2),
                    hero=dict(tremble=1.6, sink=0.14, sink_rate=1.6)),
    "olympus5": dict(seconds=5.0, target=(0, 0, 8.6), orbit=(14, -8), dolly=(-1.5, 1.8), lift=(-0.5, 1.0),
                     hero=dict(pulse=0.025, pulse_rate=1.2, rise=0.18)),
    "santa5": dict(seconds=7.0, target=(0, 1, 7.6), orbit=(-6, 6), dolly=(-3.5, 0.2), lift=(0.4, 0.1),
                   hero=dict(pulse=0.03, pulse_rate=0.9), boss=dict(pulse=0.025, pulse_rate=0.9, phase=math.pi),
                   snow=4.0),
    "pumpgod5": dict(seconds=8.0, target=(0.8, 0, 9.0), orbit=(9, -5), dolly=(-2.5, 0.3), lift=(0.3, 2.2),
                     hero=dict(pulse=0.025, pulse_rate=0.8), boss=dict(bob=0.55, bob_rate=0.45), fire=True),
    "icon5": dict(seconds=5.0, target=(0, 0, 6.4), orbit=(-4, 3), dolly=(-3.6, -0.6), lift=(-1.0, -0.6),
                  hero=dict(pulse=0.04, pulse_rate=0.5), square=True),
}


def characters():
    """Personnages : héros (tout ce qui n'est pas décor, lumière ou caméra) et boss (masque « boss »)"""
    hero, boss = [], []
    for o in scene.objects:
        if o == cam or o.type in ("LIGHT", "CAMERA") or o.hide_render and o.type != "ARMATURE":
            continue
        cols = set(o.users_collection)
        if DECOR in cols or NO_INK in cols:
            continue
        (boss if o.get("mask") == "boss" else hero).append(o)
    return hero, boss


def rig_group(objs, name, extra=()):
    """Un Empty au pied du groupe ; les objets racines du groupe lui sont attachés (on anime l'Empty)"""
    allset = set(objs) | set(extra)
    if not objs:
        return None
    lo, hi = bounds([o for o in objs if o.type == "MESH" and not o.hide_render] or objs)
    pivot = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    e = bpy.data.objects.new(name, None)
    scene.collection.objects.link(e)
    e.location = pivot
    bpy.context.view_layer.update()
    for o in allset:
        if o.parent is None or o.parent not in allset:
            mw = o.matrix_world.copy()
            o.parent = e
            o.matrix_parent_inverse = e.matrix_world.inverted()
            o.matrix_world = mw
    return e


def animate_group(e, spec, frames, seed):
    if e is None or not spec:
        return
    base = e.location.copy()
    for f in range(1, frames + 1):
        t = (f - 1) / FPS
        loc = base.copy()
        rot = [0.0, 0.0, 0.0]
        s = 1.0
        if "tremble" in spec:
            a = math.radians(spec["tremble"])
            rot[0] = a * 0.6 * noise(t * 1.7, seed)
            rot[1] = a * noise(t * 2.1, seed + 3)
        if "sink" in spec:
            loc.z -= spec["sink"] * abs(math.sin(t * math.pi * spec.get("sink_rate", 1.0)))
        if "pulse" in spec:
            k = 0.5 - 0.5 * math.cos(t * 2 * math.pi * spec.get("pulse_rate", 1.0) + spec.get("phase", 0.0))
            s = 1 + spec["pulse"] * k
        if "rise" in spec:
            loc.z += spec["rise"] * (0.5 - 0.5 * math.cos(t * 2 * math.pi * spec.get("pulse_rate", 1.0)))
        if "bob" in spec:
            loc.z += spec["bob"] * math.sin(t * 2 * math.pi * spec.get("bob_rate", 0.5))
            rot[1] += math.radians(1.5) * math.sin(t * 2 * math.pi * spec.get("bob_rate", 0.5) + 1.0)
        e.location = loc
        e.rotation_euler = rot
        e.scale = (s, s, s)
        e.keyframe_insert("location", frame=f)
        e.keyframe_insert("rotation_euler", frame=f)
        e.keyframe_insert("scale", frame=f)


def animate_camera(spec, frames):
    target = Vector(spec["target"])
    start = cam.location.copy()
    rel = start - target
    focus0 = cam_data.dof.focus_distance
    for f in range(1, frames + 1):
        u = (f - 1) / max(1, frames - 1)
        k = ease(u) if not spec.get("square") else ease_out(u)
        ang = math.radians(spec["orbit"][0] + (spec["orbit"][1] - spec["orbit"][0]) * k)
        r = Matrix.Rotation(ang, 3, "Z") @ rel
        dist = r.length
        d = spec["dolly"][0] + (spec["dolly"][1] - spec["dolly"][0]) * k
        r = r.normalized() * max(dist - d, 2.0)
        pos = target + r + Vector((0, 0, spec["lift"][0] + (spec["lift"][1] - spec["lift"][0]) * k))
        # Légère caméra à l'épaule
        t = (f - 1) / FPS
        pos += Vector((noise(t * 0.35, 1) * 0.05, 0, noise(t * 0.3, 5) * 0.04))
        cam.location = pos
        cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
        cam_data.dof.focus_distance = focus0 + ((target - pos).length - (target - start).length)
        cam.keyframe_insert("location", frame=f)
        cam.keyframe_insert("rotation_euler", frame=f)
        cam_data.dof.keyframe_insert("focus_distance", frame=f)


def animate_decor(spec, frames):
    flakes = [o for o in scene.objects if o.type == "MESH" and o.active_material and o.active_material.name.startswith("Flake")]
    fall = spec.get("snow", 0.0)
    if fall:
        import random
        rnd = random.Random(4)
        for o in flakes:
            z0 = o.location.z
            sway = rnd.uniform(0, 6.28)
            speed = fall * rnd.uniform(0.7, 1.3) / (frames / FPS)
            for f in (1, frames // 2, frames):
                t = (f - 1) / FPS
                o.location.z = z0 - speed * t
                o.location.x += 0.0
                o.keyframe_insert("location", frame=f)
            o.location.z = z0
    if spec.get("fire"):
        flames = [o for o in scene.objects if o.name.startswith("Flame")]
        for i, o in enumerate(flames):
            s0 = o.scale.copy()
            for f in range(1, frames + 1, 2):
                t = (f - 1) / FPS
                k = 1 + 0.18 * noise(t * 2.5, i * 1.7)
                o.scale = (s0.x * (1 + 0.08 * noise(t * 3, i)), s0.y * (1 + 0.08 * noise(t * 3, i + 9)), s0.z * k)
                o.keyframe_insert("scale", frame=f)
            o.scale = s0


def render_sequence(name, frames):
    folder = os.path.join(VOUT, name)
    os.makedirs(folder, exist_ok=True)
    scene.frame_start, scene.frame_end, scene.frame_step = 1, frames, VSTEP
    scene.render.fps = FPS
    scene.render.resolution_x, scene.render.resolution_y = VW, VH
    scene.cycles.samples = VSAMPLES
    scene.cycles.use_denoising = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = os.path.join(folder, "f_")
    bpy.ops.render.render(animation=True)
    # Masques (comme mask_pass, mais pour toute la séquence)
    hidden = []
    for o in scene.objects:
        if o.hide_render:
            continue
        cols = set(o.users_collection)
        if o.type not in ("MESH", "CURVE") or DECOR in cols or NO_INK in cols:
            o.hide_render = True
            hidden.append(o)
    world, transparent = scene.world, scene.render.film_transparent
    scene.world = bpy.data.worlds.new("MaskWorld")
    white = bpy.data.materials.get("MaskWhite") or emissive("MaskWhite", (1, 1, 1, 1), 1.0)
    vl = bpy.context.view_layer
    vl.material_override = white
    scene.render.film_transparent = True
    scene.cycles.samples = 6
    scene.cycles.use_denoising = False
    use_fs = scene.render.use_freestyle
    scene.render.use_freestyle = False
    scene.render.filepath = os.path.join(folder, "m_")
    bpy.ops.render.render(animation=True)
    if any(o.get("mask") == "boss" for o in scene.objects if not o.hide_render):
        others = [o for o in scene.objects if not o.hide_render and o.get("mask") != "boss"]
        for o in others:
            o.hide_render = True
        scene.render.filepath = os.path.join(folder, "b_")
        bpy.ops.render.render(animation=True)
        for o in others:
            o.hide_render = False
    vl.material_override = None
    scene.world, scene.render.film_transparent = world, transparent
    scene.cycles.use_denoising = True
    scene.render.use_freestyle = use_fs
    for o in hidden:
        o.hide_render = False
    print("Video shot:", name, frames, "frames")


_reset_still = reset


def reset():  # comme celui des vignettes, et la caméra perd les mouvements du plan précédent
    cam.animation_data_clear()
    cam_data.animation_data_clear()
    scene.frame_set(1)
    _reset_still()


def finish(name, w, h):  # remplace celui des vignettes : on filme au lieu de photographier
    spec = PLAN[name]
    frames = int(round(spec["seconds"] * FPS))
    if spec.get("square"):
        # Même cadrage vertical que l'icône carrée, élargi à 16:9
        cam_data.sensor_fit = "VERTICAL"
        cam_data.sensor_height = cam_data.sensor_width
    else:
        cam_data.sensor_fit = "AUTO"
    hero_objs, boss_objs = characters()
    halos = [o for o in scene.objects if o.active_material and o.active_material.name.startswith("Halo")]
    e_hero = rig_group(hero_objs, "HeroRig")
    e_boss = rig_group(boss_objs, "BossRig", extra=halos) if boss_objs else None
    animate_group(e_hero, spec.get("hero"), frames, 1)
    animate_group(e_boss, spec.get("boss"), frames, 7)
    animate_camera(spec, frames)
    animate_decor(spec, frames)
    render_sequence(name, frames)


SHOTS_V = [s for s in os.environ.get("MOG_VSHOTS", "garage5,olympus5,santa5,pumpgod5,icon5").split(",") if s]
for s in SHOTS_V:
    globals()["shot_" + s]()
