"""Rendus 3D de la page du jeu (icône, vignettes), fond transparent, avec les vrais modèles du jeu.

    blender -b assets/blender/wardrobe.blend --python tools/blender/render_page_art.py

Variables : MOG_SHOTS (défaut : tous les plans de SHOTS, séparés par des virgules), MOG_PX (côté le plus long, défaut 1600).
Sortie : assets/export/page/raw/<plan>.png, composés ensuite par tools/make_page_art.py.
Le fichier .blend n'est jamais enregistré (lecture seule).

Les corps du jeu sont en pièces (bras, avant-bras, main…) : on les pose en les tournant autour des articulations du
squelette du jeu (assets/export/bodies/skeletons.json, en studs : Blender (x, y, z) = (origine - x, z, y)).
Les boss viennent de leurs FBX (assets/export/Boss_<id>_Rig.fbx et leur texture).
"""
import bpy, os, math, json
from mathutils import Vector, Matrix

ROOT = r"C:\Users\antoi\Documents\MogLife"
EXPORT = os.path.join(ROOT, "assets", "export")
OUT = os.path.join(EXPORT, "page", "raw")
os.makedirs(OUT, exist_ok=True)
SKELETONS = json.load(open(os.path.join(EXPORT, "bodies", "skeletons.json"), encoding="utf-8"))
PX = int(os.environ.get("MOG_PX", "1600"))
STAGES = ["Normie", "GymRat", "Bro", "Chad", "Alpha", "Gigachad", "GodMogger"]

scene = bpy.context.scene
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
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"  # couleurs franches, comme dans le jeu
scene.view_settings.exposure = -0.35
scene.world.color = (0.28, 0.22, 0.34)

# Tout est caché ; chaque plan copie ce dont il a besoin
SOURCES = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
for o in list(scene.objects):
    if o.type in ("LIGHT", "CAMERA"):
        bpy.data.objects.remove(o, do_unlink=True)
for lc in bpy.context.view_layer.layer_collection.children:
    lc.exclude = False
for o in SOURCES.values():
    o.hide_render = True
    o.hide_viewport = True

cam_data = bpy.data.cameras.new("PageCam")
cam = bpy.data.objects.new("PageCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

PART_OF = (
    "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "UpperTorso", "LowerTorso", "Head", "RightUpperLeg", "RightLowerLeg", "RightFoot",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
)


def part_of(name, stage):
    """Partie du corps d'un objet du corps (Stage_Part[_x]) ou d'un objet de style (Stage__Item__Part[_x])"""
    rest = name.split("__")[-1] if "__" in name else name[len(stage) + 1:]
    for part in PART_OF:
        if rest == part or rest.startswith(part + "_"):
            return part
    return "UpperTorso"


# Poses : angles (degrés) autour de l'axe avant-arrière (Y), pour le bras droit ; le gauche est en miroir.
# upper : le bras s'écarte du corps (90 = à l'horizontale) ; fore : l'avant-bras plie en plus, dans le même plan ;
# twist : le bras avance (rotation autour de X, positif = vers l'avant)
POSES = {
    "Rest": {"upper": 8, "fore": 0, "twist": 0},
    "DoubleBiceps": {"upper": 72, "fore": 128, "twist": 0, "hand": 75},
    "Flex": {"upper": 80, "fore": 96, "twist": 10},
    "Hips": {"upper": 38, "fore": -70, "twist": -12},  # poings sur les hanches
}


def rot_about(pivot, axis, degrees):
    return Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(degrees), 4, axis) @ Matrix.Translation(-pivot)


def srgb(r, g, b):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b), 1)


# Teintes par défaut du jeu (src/shared/Config/Look.luau, Defaults) : la couleur transparaît là où la texture est
# transparente (voile en Overlay, D119)
TINTS = {
    "Skin": srgb(238, 192, 156),
    "Hair": srgb(112, 72, 42),
    "Eyes": srgb(112, 70, 40),
    "Shorts": srgb(52, 92, 202),
    "Top": srgb(142, 146, 156),
}
tinted_mats = {}


def tint_of(name, stage):
    if "__" in name:
        for t in ("Skin", "Hair"):
            if name.endswith("_" + t):
                return t
        return None
    rest = name[len(stage) + 1:]
    if rest.endswith("_Hair") or rest.startswith("Head_Brow"):
        return "Hair"
    if rest.endswith("_Eyes"):
        return "Eyes"
    if rest.endswith("_Shorts"):
        return "Shorts"
    if rest.endswith("_Top"):
        return "Top"
    return "Skin"


exported_atlas = {}


def tinted(mat, tint, stage):
    """Matériau teint : l'atlas exporté pour le jeu (avec la transparence du voile) par-dessus la teinte"""
    key = (mat.name, tint)
    if key not in tinted_mats:
        m = mat.copy()
        nt = m.node_tree
        tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
        if mat.name.startswith("Body"):
            if stage not in exported_atlas:
                exported_atlas[stage] = bpy.data.images.load(os.path.join(EXPORT, "bodies", f"Body_{stage}.png"))
            tex.image = exported_atlas[stage]
            tex.interpolation = "Closest"
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        a_color = next(i for i in mix.inputs if i.identifier == "A_Color")
        a_color.default_value = TINTS[tint]
        nt.links.new(tex.outputs["Alpha"], mix.inputs["Factor"])
        nt.links.new(tex.outputs["Color"], mix.inputs["B"])
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.38 if tint == "Skin" else 0.55  # peau huilée de culturiste
        tinted_mats[key] = m
    return tinted_mats[key]


def place_stage(stage, origin, facing=0.0, pose="Rest", expression="Confident", items=(), scale=1.0, left_pose=None):
    """Copie le corps d'un stade (et ses objets de style) en origin, tourné de facing degrés autour de Z, posé"""
    base = None
    made = []
    for name, src in SOURCES.items():
        if name.startswith(stage + "__"):
            item = name.split("__")[1]
            if item not in items:
                continue
        elif name.startswith(stage + "_") and not name.startswith(stage + "F_"):
            rest = name[len(stage) + 1:]
            if rest.startswith("Head_Brow") or rest.startswith("Head_Mouth"):
                if not rest.endswith(expression):
                    continue
            if any(t in rest for t in ("_Top", "_Shorts")) and "NoClothes" in items:
                continue
        else:
            continue
        o = src.copy()
        o.data = src.data
        tint = tint_of(name, stage)
        if tint and o.data.materials:
            # Les objets du .blend portent un matériau d'aperçu (attaché à l'objet) : on met le nôtre à la place
            for slot in o.material_slots:
                slot.link = "OBJECT"
                slot.material = tinted(src.data.materials[0], tint, stage)
        scene.collection.objects.link(o)
        o.hide_render = False
        o.hide_viewport = False
        base = base or Vector(src.location)
        made.append((o, part_of(name, stage)))
    joints = SKELETONS[stage]["joints"]

    def J(name):
        x, y, z = joints[name]
        return Vector((base.x - x, base.y + z, base.z + y))

    poses = {"Right": POSES[pose], "Left": POSES[left_pose or pose]}
    for side, sign in (("Right", 1), ("Left", -1)):
        p = poses[side]
        shoulder, elbow = J(side + "Shoulder"), J(side + "Elbow")
        # Le bras droit est du côté -X de Blender : écarter = tourner autour de +Y
        upper = rot_about(shoulder, "Y", sign * p["upper"]) @ rot_about(shoulder, "X", -p["twist"])
        new_elbow = upper @ elbow
        fore = rot_about(new_elbow, "Y", sign * p["fore"]) @ upper
        if p.get("wrist"):
            # Le poing tourne autour de l'avant-bras (phalanges vers l'avant)
            wrist = fore @ J(side + "Wrist")
            axis = (wrist - new_elbow).normalized()
            fore = Matrix.Translation(new_elbow) @ Matrix.Rotation(math.radians(sign * p["wrist"]), 4, axis) @ Matrix.Translation(-new_elbow) @ fore
        hand = fore
        if p.get("hand"):
            # La main se replie au poignet vers la tête (poing contracté)
            hand = rot_about(fore @ J(side + "Wrist"), "Y", sign * p["hand"]) @ fore
        for o, part in made:
            if part == side + "UpperArm":
                o.matrix_world = upper @ o.matrix_world
            elif part == side + "LowerArm":
                o.matrix_world = fore @ o.matrix_world
            elif part == side + "Hand":
                o.matrix_world = hand @ o.matrix_world
    # Placement : origine du corps au sol en origin, tourné et mis à l'échelle
    place = Matrix.Translation(origin) @ Matrix.Rotation(math.radians(facing), 4, "Z") @ Matrix.Scale(scale, 4) @ Matrix.Translation(-base)
    for o, _ in made:
        o.matrix_world = place @ o.matrix_world
    return [o for o, _ in made]


def textured(mat, image):
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if not bsdf:
        return
    link = bsdf.inputs["Base Color"].links
    if link and link[0].from_node.type == "TEX_IMAGE" and link[0].from_node.image:
        return
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.6


def place_boss(boss, origin, facing=0.0, height=None):
    """Importe un boss (FBX du jeu), pieds au sol en origin, tourné de facing degrés ; height : hauteur voulue"""
    before = set(scene.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(EXPORT, f"Boss_{boss}_Rig.fbx"))
    new = [o for o in scene.objects if o not in before]
    tex_path = os.path.join(EXPORT, f"Boss_{boss}_texture.png")
    image = bpy.data.images.load(tex_path) if os.path.exists(tex_path) else None
    meshes = [o for o in new if o.type == "MESH"]
    for o in meshes:
        for slot in o.material_slots:
            if slot.material and image:
                textured(slot.material, image)
    bpy.context.view_layer.update()
    lo, hi = bounds(meshes)
    roots = [o for o in new if o.parent is None]
    factor = (height / (hi.z - lo.z)) if height else 1.0
    center = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    place = Matrix.Translation(origin) @ Matrix.Rotation(math.radians(facing), 4, "Z") @ Matrix.Scale(factor, 4) @ Matrix.Translation(-center)
    for o in roots:
        o.matrix_world = place @ o.matrix_world
    bpy.context.view_layer.update()
    return new


def bounds(objs):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
    return lo, hi


def light(name, loc, energy, size, color=(1, 1, 1), target=(0, 0, 4)):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.size = size
    ld.color = color
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lo)
    return lo


def aim_camera(target, direction, lens, distance):
    cam_data.lens = lens
    cam.location = Vector(target) + Vector(direction).normalized() * distance
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()


def render(name, width, height, objs, lights, folder=OUT):
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = os.path.join(folder, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("Page art:", scene.render.filepath)
    for o in objs + lights:
        bpy.data.objects.remove(o, do_unlink=True)


HERO_ITEMS = ("Headband", "Sweatbands")
WARM = (1.0, 0.86, 0.68)
MAGENTA = (1.0, 0.35, 0.8)
CYAN = (0.35, 0.8, 1.0)
GOLD = (1.0, 0.75, 0.3)


def shot_icon():
    """Icône : GOD MOGGER en double biceps, plan taille, légère contre-plongée"""
    objs = place_stage("GodMogger", Vector((0, 0, 0)), facing=-14, pose="DoubleBiceps", items=HERO_ITEMS,
                       expression=os.environ.get("MOG_EXPR", "Determined"))
    lights = [
        light("Key", (-7, -12, 11), 2600, 7, WARM, (0, 0, 6)),
        light("Fill", (10, -9, 4), 700, 12, (0.75, 0.8, 1.0), (0, 0, 5)),
        light("RimL", (-8, 7, 8), 9000, 3, MAGENTA, (0, 0, 6)),
        light("RimR", (8, 7, 8), 9000, 3, GOLD, (0, 0, 6)),
    ]
    aim_camera((0, 0, 6.5), (0.16, -1, -0.12), 60, 14.5)
    side = int(PX * 0.64)
    render("icon_hero", side, side, objs, lights)


def shot_lineup():
    """Vignette « progression » : les 7 stades côte à côte, de Normie (inquiet) au GOD MOGGER (double biceps)"""
    looks = {
        "Normie": ("Rest", "Nervous"),
        "GymRat": ("Rest", "Nervous"),
        "Bro": ("Hips", "Confident"),
        "Chad": ("Hips", "Confident"),
        "Alpha": ("Flex", "Confident"),
        "Gigachad": ("Flex", "Determined"),
        "GodMogger": ("DoubleBiceps", "Determined"),
    }
    objs = []
    x = 0.0
    for stage in STAGES:
        pose, expression = looks[stage]
        made = place_stage(stage, Vector((0, 0, 0)), facing=-12, pose=pose, expression=expression,
                           items=HERO_ITEMS if stage == "GodMogger" else ())
        bpy.context.view_layer.update()
        lo, hi = bounds(made)
        shift = Vector((x - lo.x, 0, 0))
        for o in made:
            o.matrix_world = Matrix.Translation(shift) @ o.matrix_world
        x += (hi.x - lo.x) + 0.35
        objs += made
    bpy.context.view_layer.update()
    lo, hi = bounds(objs)
    center = (lo + hi) / 2
    lights = [
        light("Key", (center.x - 8, -18, 14), 6000, 12, WARM, (center.x, 0, 3.5)),
        light("Fill", (center.x + 14, -12, 5), 1500, 16, (0.75, 0.8, 1.0), (center.x, 0, 3)),
        light("RimL", (lo.x - 4, 8, 9), 9000, 5, MAGENTA, (center.x, 0, 4)),
        light("RimR", (hi.x + 4, 8, 9), 9000, 5, GOLD, (center.x, 0, 4)),
    ]
    width = hi.x - lo.x
    aim_camera((center.x, 0, hi.z * 0.5), (0.0, -1, 0.06), 85, width * 1.12 / (2 * math.tan(math.atan(18 / 85))))
    render("lineup", PX, int(PX * 9 / 16), objs, lights)


def shot_versus(boss, boss_height):
    """Vignette combat : GOD MOGGER (à gauche, double biceps) face à un boss (à droite)"""
    objs = place_stage("GodMogger", Vector((-4.4, 0, 0)), facing=32, pose="DoubleBiceps", items=HERO_ITEMS,
                       expression="Determined")
    objs += [o for o in place_boss(boss, Vector((4.6, 0.6, 0)), facing=-30, height=boss_height)]
    lights = [
        light("Key", (-4, -16, 13), 5200, 12, WARM, (0, 0, 4.5)),
        light("Fill", (12, -12, 5), 1300, 16, (0.75, 0.8, 1.0), (0, 0, 4)),
        light("RimL", (-12, 6, 9), 10000, 5, MAGENTA, (-4, 0, 5)),
        light("RimR", (12, 6, 9), 10000, 5, CYAN, (4, 0, 5)),
    ]
    aim_camera((0.2, 0, 5.0), (0.0, -1, -0.03), 50, 31)
    render("versus_" + boss, PX, int(PX * 9 / 16), objs, lights)


BADGE_RAW = os.path.join(EXPORT, "badges", "raw")
BOSSES = ["Kevin", "Brayan", "CoachTurbo", "NoLegs", "BlockKing", "PumpGod", "ElfChief", "Reindeer", "Santa"]
# Cadrage du buste par boss : hauteur cadrée (studs, boss de 8 de haut), décalages horizontal et vertical du centre
BUST_FRAME = {
    "Kevin": (4.0, 0.2, 0.6),
    "Brayan": (4.4, 0.0, -0.2),
    "CoachTurbo": (4.8, 0.0, -0.2),
    "NoLegs": (6.4, 0.3, -0.5),
    "BlockKing": (7.0, 0.7, -0.5),
    "PumpGod": (7.0, 0.0, -0.9),
    "ElfChief": (5.4, 0.2, 0.0),
    "Reindeer": (6.0, 0.0, 0.4),
    "Santa": (6.6, 0.5, 0.1),
}


def head_of(objs):
    for arm in (o for o in objs if o.type == "ARMATURE"):
        bone = next((b for b in arm.data.bones if b.name.lower().endswith("head")), None)
        if bone:
            return arm.matrix_world @ ((bone.head_local + bone.tail_local) / 2)
    return None


def shot_boss_bust(boss):
    """Badge : buste du boss en trois quarts, la tête dans le tiers haut du médaillon"""
    objs = place_boss(boss, Vector((0, 0, 0)), facing=-24, height=8.0)
    lo, hi = bounds(objs)
    head = head_of(objs) or Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z - 1.2))
    span, dx, dz = BUST_FRAME.get(boss, (6.2, 0.0, 0.0))
    target = Vector((head.x * 0.6 + dx, head.y, head.z - span * 0.14 + dz))
    lights = [
        light("Key", (-6, -12, 12), 3200, 8, WARM, target),
        light("Fill", (10, -9, 4), 900, 12, (0.75, 0.8, 1.0), target),
        light("RimL", (-8, 7, 9), 8000, 3, MAGENTA, target),
        light("RimR", (8, 7, 9), 8000, 3, GOLD, target),
    ]
    aim_camera(target, (0.3, -1, 0.05), 70, span / (2 * math.tan(math.atan(18 / 70))))
    render("Bust_" + boss, 1024, 1024, objs, lights, BADGE_RAW)


def shot_hero_bust():
    """Badges du joueur (stade GOD MOGGER, Ascension, premier S) : GOD MOGGER en double biceps, plan poitrine"""
    objs = place_stage("GodMogger", Vector((0, 0, 0)), facing=-12, pose="DoubleBiceps", items=HERO_ITEMS,
                       expression="Determined")
    lights = [
        light("Key", (-7, -12, 11), 2600, 7, WARM, (0, 0, 6.5)),
        light("Fill", (10, -9, 4), 700, 12, (0.75, 0.8, 1.0), (0, 0, 6)),
        light("RimL", (-8, 7, 8), 9000, 3, MAGENTA, (0, 0, 6.5)),
        light("RimR", (8, 7, 8), 9000, 3, GOLD, (0, 0, 6.5)),
    ]
    aim_camera((0, 0, 6.0), (0.14, -1, -0.08), 60, 14.2)
    render("Bust_GodMogger", 1024, 1024, objs, lights, BADGE_RAW)


SHOTS = {
    "icon": shot_icon,
    "hero_bust": shot_hero_bust,
    **{"bust_" + b: (lambda b=b: shot_boss_bust(b)) for b in BOSSES},
    "lineup": shot_lineup,
    "versus_PumpGod": lambda: shot_versus("PumpGod", 9.0),
    "versus_Santa": lambda: shot_versus("Santa", 8.8),
}

for shot in [s for s in os.environ.get("MOG_SHOTS", ",".join(SHOTS)).split(",") if s]:
    SHOTS[shot]()
