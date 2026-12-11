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
    # Développé au-dessus de la tête (comme l'écran de chargement) : coude un peu au-dessus de l'épaule, avant-bras
    # vertical, la barre dans les mains ; Struggle : le même, écrasé par la barre
    "Press": {"upper": 98, "fore": 80, "twist": 8, "hand": -10},
    "PressHigh": {"upper": 128, "fore": 50, "twist": 6, "hand": -10},
    "Struggle": {"upper": 74, "fore": 66, "twist": 12, "hand": -10},
    # Double biceps de vignette : bras à l'horizontale, avant-bras dressés un peu en arrière, poings serrés
    "Biceps": {"upper": 94, "fore": 104, "twist": -16, "hand": 75, "wrist": 90},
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


def tinted(mat, tint, stage, clean=True):
    """Matériau teint : l'atlas exporté pour le jeu (avec la transparence du voile) par-dessus la teinte"""
    key = (mat.name, tint, clean)
    if key not in tinted_mats:
        m = mat.copy()
        nt = m.node_tree
        tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
        if mat.name.startswith("Body"):
            if stage not in exported_atlas:
                exported_atlas[stage] = bpy.data.images.load(os.path.join(EXPORT, "bodies", f"Body_{stage}.png"))
            tex.image = exported_atlas[stage]
            tex.interpolation = os.environ.get("MOG_INTERP", "Closest")
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        a_color = next(i for i in mix.inputs if i.identifier == "A_Color")
        a_color.default_value = TINTS[tint]
        if tint == "Skin" and os.environ.get("MOG_SKIN_RGB"):
            a_color.default_value = srgb(*[int(v) for v in os.environ["MOG_SKIN_RGB"].split(",")])
        noise = float(os.environ.get("MOG_SKIN_NOISE", "0.25")) if (tint == "Skin" and clean) else 1.0
        color_out = None
        if noise < 1.0:
            # Atténue le grain de l'atlas (256 px) sur la peau : en gros plan il fait des taches
            mul = nt.nodes.new("ShaderNodeMath")
            mul.operation = "MULTIPLY"
            mul.inputs[1].default_value = noise
            nt.links.new(tex.outputs["Alpha"], mul.inputs[0])
            nt.links.new(mul.outputs[0], mix.inputs["Factor"])
            bsdf.inputs["Subsurface Weight"].default_value = 0.12
            bsdf.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.2)
            cav = float(os.environ.get("MOG_CAVITY", "0"))
            if cav:
                # Relief des muscles : les creux (occlusion locale) s'assombrissent et rougissent un peu, comme une
                # peau réelle entre deux muscles ; les bosses restent claires
                ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
                ao.inputs["Distance"].default_value = float(os.environ.get("MOG_CAVITY_DIST", "0.45"))
                ao.samples = 16
                ramp = nt.nodes.new("ShaderNodeValToRGB")
                ramp.color_ramp.elements[0].position = 0.25
                ramp.color_ramp.elements[0].color = (0.35, 0.12, 0.08, 1)
                ramp.color_ramp.elements[1].position = 0.95
                ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
                nt.links.new(ao.outputs["AO"], ramp.inputs["Fac"])
                shade = nt.nodes.new("ShaderNodeMix")
                shade.data_type = "RGBA"
                shade.blend_type = "MULTIPLY"
                shade.inputs["Factor"].default_value = cav
                nt.links.new(mix.outputs["Result"], next(i for i in shade.inputs if i.identifier == "A_Color"))
                nt.links.new(ramp.outputs["Color"], next(i for i in shade.inputs if i.identifier == "B_Color"))
                color_out = shade.outputs["Result"]
        else:
            nt.links.new(tex.outputs["Alpha"], mix.inputs["Factor"])
        nt.links.new(tex.outputs["Color"], mix.inputs["B"])
        nt.links.new(color_out if color_out else mix.outputs["Result"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.38 if tint == "Skin" else 0.55  # peau huilée de culturiste
        oil = float(os.environ.get("MOG_OIL", "0")) if tint == "Skin" else 0.0
        if oil:
            # Peau huilée de culturiste : vernis brillant qui dessine chaque muscle
            bsdf.inputs["Coat Weight"].default_value = oil
            bsdf.inputs["Coat Roughness"].default_value = 0.12
            bsdf.inputs["Roughness"].default_value = 0.32
        tinted_mats[key] = m
    return tinted_mats[key]


LAST_POSE = {}  # matrices de la dernière pose (bras, placement) : le corps anatomique des vignettes les suit


def place_stage(stage, origin, facing=0.0, pose="Rest", expression="Confident", items=(), scale=1.0, left_pose=None,
                head_scale=1.0):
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
                slot.material = tinted(src.data.materials[0], tint, stage, clean="Foot" not in name)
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
        LAST_POSE[side] = (upper, fore, hand)
        for o, part in made:
            if part == side + "UpperArm":
                o.matrix_world = upper @ o.matrix_world
            elif part == side + "LowerArm":
                o.matrix_world = fore @ o.matrix_world
            elif part == side + "Hand":
                o.matrix_world = hand @ o.matrix_world
    if head_scale != 1.0:
        # Tête grossie autour du cou (exagération de vignette)
        neck = J("Neck")
        grow = Matrix.Translation(neck) @ Matrix.Scale(head_scale, 4) @ Matrix.Translation(-neck)
        for o, part in made:
            if part == "Head":
                o.matrix_world = grow @ o.matrix_world
    # Placement : origine du corps au sol en origin, tourné et mis à l'échelle
    place = Matrix.Translation(origin) @ Matrix.Rotation(math.radians(facing), 4, "Z") @ Matrix.Scale(scale, 4) @ Matrix.Translation(-base)
    LAST_POSE.update(place=place, J=J, head=head_scale, base=Vector(base))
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


# ------------------------------------------------------------------------------------------- page du jeu, version 2
# Rendus Cycles (ombre au sol sur un « attrape-ombre »), contour d'encre de BD (Freestyle), barre géante en accessoire.
INK_LIN = srgb(29, 20, 48)[:3]
PLATE_COLORS = [srgb(255, 196, 60), srgb(230, 60, 70), srgb(120, 60, 220), srgb(40, 190, 120), srgb(45, 40, 60)]


NO_INK = bpy.data.collections.new("NoInk")
scene.collection.children.link(NO_INK)


def page_look(lines=True, thickness=3.0):
    """Cycles + contour Freestyle (silhouettes seulement, comme l'encre de l'interface)"""
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(os.environ.get("MOG_SAMPLES", "96"))
    scene.cycles.use_denoising = True
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.get_devices()
        for kind in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
            try:
                prefs.compute_device_type = kind
            except TypeError:
                continue
            devs = [d for d in prefs.devices if d.type == kind]
            if devs:
                for d in devs:
                    d.use = True
                scene.cycles.device = "GPU"
                break
    except Exception as e:  # noqa
        print("GPU off:", e)
    w = scene.world
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.42, 0.3, 0.6, 1)  # reflets violets de l'interface sur le métal
    bg.inputs["Strength"].default_value = float(os.environ.get("MOG_WORLD", "0.9"))
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = float(os.environ.get("MOG_EXPOSURE", "-0.45"))
    scene.render.use_freestyle = lines
    if lines:
        scene.render.line_thickness_mode = "ABSOLUTE"
        scene.render.line_thickness = thickness
        fs = bpy.context.view_layer.freestyle_settings
        fs.crease_angle = math.radians(120)
        ls = fs.linesets[0] if fs.linesets else fs.linesets.new("Ink")
        ls.select_by_visibility = True
        ls.select_by_edge_types = True
        ls.select_silhouette = True
        ls.select_border = False  # les pièces du corps sont séparées : pas de trait à chaque jointure
        ls.select_crease = False
        ls.select_external_contour = True
        ls.select_by_collection = True
        ls.collection = NO_INK
        ls.collection_negation = "EXCLUSIVE"  # le sol (attrape-ombre) n'a pas de contour
        ls.linestyle.color = INK_LIN
        ls.linestyle.thickness = thickness * PX / 1600
        scene.render.line_thickness = 1.0


def ground(z=0.0, size=80):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    g = bpy.context.active_object
    g.is_shadow_catcher = True
    for c in g.users_collection:
        c.objects.unlink(g)
    NO_INK.objects.link(g)
    return g


def metal(name, color, rough=0.22, metallic=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = color
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    return m


def hand_points(objs):
    pts = {}
    for side in ("Right", "Left"):
        hs = [o for o in objs if (side + "Hand") in o.name and o.type == "MESH"]
        lo, hi = bounds(hs)
        pts[side] = (lo + hi) / 2 - Vector((0, 0, (hi.z - lo.z) * 0.18))  # la barre dans la paume
    return pts["Right"], pts["Left"]


def barbell(p_right, p_left, length, radius, plates, bend, gold=False):
    """Barre entre les deux mains, qui plie aux bouts (bend studs) ; plates : [(rayon, épaisseur)] du centre vers le bout"""
    made = []
    center = (p_right + p_left) / 2
    axis = (p_left - p_right).normalized()
    half_grip = (p_left - p_right).length / 2
    half = length / 2
    up = Vector((0, 0, 1))

    def at(t):  # t en studs le long de la barre depuis le centre
        out = max(0.0, abs(t) - half_grip * 0.6) / (half - half_grip * 0.6)
        return center + axis * t - up * bend * out * out

    curve = bpy.data.curves.new("Bar", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = 6
    spl = curve.splines.new("POLY")
    n = 40
    spl.points.add(n)
    for i in range(n + 1):
        t = -half + length * i / n
        spl.points[i].co = (*at(t), 1)
    bar = bpy.data.objects.new("Bar", curve)
    bar.data.materials.append(metal("Chrome", (0.9, 0.9, 0.95, 1), 0.12))
    scene.collection.objects.link(bar)
    made.append(bar)
    for side in (-1, 1):
        x = half_grip + 1.2
        for k, (r, th) in enumerate(plates):
            t = side * (x + th / 2)
            p = at(t)
            d = (at(t + 0.05) - at(t - 0.05)).normalized()
            bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=th, location=p)
            c = bpy.context.active_object
            c.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
            bpy.ops.object.shade_smooth()
            col = srgb(255, 196, 60) if gold else PLATE_COLORS[k % len(PLATE_COLORS)]
            c.data.materials.append(metal("Plate%d" % k, col, 0.32 if gold else 0.45, 0.75 if gold else 0.1))
            made.append(c)
            # Moyeu chromé
            bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=radius * 2.2, depth=th + 0.08, location=p)
            hub = bpy.context.active_object
            hub.rotation_euler = c.rotation_euler
            hub.data.materials.append(metal("Hub", (0.9, 0.9, 0.95, 1), 0.15))
            made.append(hub)
            x += th + 0.06
        # Collier de serrage
        t = side * (x + 0.2)
        p = at(t)
        d = (at(t + 0.05) - at(t - 0.05)).normalized()
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=radius * 2.6, depth=0.4, location=p)
        cl = bpy.context.active_object
        cl.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        cl.data.materials.append(metal("Collar", (0.9, 0.9, 0.95, 1), 0.15))
        made.append(cl)
    return made


def pose_boss(objs, upper, fore, twist=0.0):
    """Bras du boss : même convention que POSES (bras droit côté -X, écarter = tourner autour de +Y)"""
    arm = next(o for o in objs if o.type == "ARMATURE")
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for side, sign in (("Right", 1), ("Left", -1)):
        for bone, ang in ((side + "UpperArm", upper), (side + "LowerArm", fore)):
            pb = arm.pose.bones[bone]
            bpy.context.view_layer.update()
            head = pb.head.copy()
            r = rot_about(head, "Y", sign * ang)
            if bone.endswith("UpperArm") and twist:
                r = r @ rot_about(head, "X", -twist)
            pb.matrix = r @ pb.matrix
            bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def shot_icon2():
    """Icône : GOD MOGGER (tête grossie) soulève une barre géante qui plie, en contre-plongée, plan poitrine"""
    page_look(thickness=float(os.environ.get("MOG_LINE", "4")))
    objs = place_stage("GodMogger", Vector((0, 0, 0)), facing=float(os.environ.get("MOG_FACE", "-14")), pose="Press",
                       items=HERO_ITEMS, expression=os.environ.get("MOG_EXPR", "Determined"), head_scale=1.8)
    bpy.context.view_layer.update()
    r, l = hand_points(objs)
    objs += barbell(r, l, 22, 0.26, [(2.6, 0.8), (2.2, 0.7), (1.8, 0.6)], 1.5, gold=True)
    lights = [
        light("Key", (-6, -14, 8), 5000, 8, WARM, (0, 0, 8)),
        light("Fill", (10, -10, 3), 1400, 14, (0.75, 0.8, 1.0), (0, 0, 7)),
        light("RimL", (-10, 8, 12), 16000, 4, MAGENTA, (0, 0, 9)),
        light("RimR", (10, 8, 12), 16000, 4, CYAN, (0, 0, 9)),
        light("Top", (0, 2, 24), 4000, 10, GOLD, (0, 0, 10)),
    ]
    aim_camera((0, 0, float(os.environ.get("MOG_TZ", "7.3"))), (0.0, -1, float(os.environ.get("MOG_TILT", "-0.06"))), 30,
               float(os.environ.get("MOG_DIST", "11")))
    side = int(PX * 0.64)
    render("icon2_hero", side, side, objs, lights)


def shot_transform():
    """Vignette transformation : le Normie écrasé par une barre vide (à gauche), le GOD MOGGER qui soulève une barre
    géante dorée (à droite)"""
    page_look(thickness=3.0)
    objs = [ground()]
    normie = place_stage("Normie", Vector((-6.2, 0, 0)), facing=20, pose="Struggle", expression="Nervous",
                         head_scale=1.4)
    bpy.context.view_layer.update()
    r, l = hand_points(normie)
    back = Vector((0, 1.0, 0.1))  # barre derrière la nuque (la tête reste visible)
    normie += barbell(r + back, l + back, 7, 0.1, [(0.75, 0.25)], 1.7)
    # Il vacille en arrière sous le poids
    lean = rot_about(Vector((-6.2, 0, 0)), "Y", -9)
    for o in normie:
        o.matrix_world = lean @ o.matrix_world
    god = place_stage("GodMogger", Vector((4.6, 0, 0)), facing=-16, pose="Press", items=HERO_ITEMS,
                      expression="Confident", head_scale=1.3)
    bpy.context.view_layer.update()
    r, l = hand_points(god)
    god += barbell(r, l, 21, 0.26, [(2.5, 0.8), (2.1, 0.7), (1.7, 0.6)], 1.5, gold=True)
    objs += normie + god
    lights = [
        light("Key", (-4, -18, 14), 7000, 12, WARM, (0, 0, 6)),
        light("Fill", (14, -12, 5), 1800, 16, (0.75, 0.8, 1.0), (0, 0, 5)),
        light("RimL", (-16, 8, 10), 14000, 5, CYAN, (-7, 0, 5)),
        light("RimR", (16, 8, 12), 16000, 5, GOLD, (5, 0, 8)),
    ]
    aim_camera((0, 0, float(os.environ.get("MOG_TZ", "5.6"))), (0.0, -1, float(os.environ.get("MOG_TILT", "-0.1"))), 35,
               float(os.environ.get("MOG_DIST", "27")))
    render("transform", PX, int(PX * 9 / 16), objs, lights)


def shot_versus2(boss, boss_height, boss_face=-28, arms=(72, 120), boss_x=4.8):
    """Vignette combat : face à face rapproché, les deux en double biceps, plan cuisses, contre-plongée"""
    page_look(thickness=3.0)
    objs = [ground()]
    objs += place_stage("GodMogger", Vector((-4.6, 0, 0)), facing=30, pose="DoubleBiceps", items=HERO_ITEMS,
                        expression="Determined", head_scale=1.3)
    b = place_boss(boss, Vector((boss_x, 0.4, 0)), facing=boss_face, height=boss_height)
    pose_boss(b, arms[0], arms[1], 0)
    objs += b
    lights = [
        light("Key", (-4, -16, 13), 6000, 12, WARM, (0, 0, 5)),
        light("Fill", (12, -12, 5), 1500, 16, (0.75, 0.8, 1.0), (0, 0, 4)),
        light("RimL", (-14, 6, 10), 15000, 5, MAGENTA, (-4, 0, 6)),
        light("RimR", (14, 6, 10), 15000, 5, CYAN, (4, 0, 6)),
    ]
    aim_camera((0.2, 0, float(os.environ.get("MOG_TZ", "5.9"))), (0.0, -1, float(os.environ.get("MOG_TILT", "-0.1"))), 32,
               float(os.environ.get("MOG_DIST", "22")))
    render("versus2_" + boss, PX, int(PX * 9 / 16), objs, lights)


SHOTS = {
    "icon": shot_icon,
    "hero_bust": shot_hero_bust,
    **{"bust_" + b: (lambda b=b: shot_boss_bust(b)) for b in BOSSES},
    "lineup": shot_lineup,
    "versus_PumpGod": lambda: shot_versus("PumpGod", 9.0),
    "versus_Santa": lambda: shot_versus("Santa", 8.8),
    "icon2": shot_icon2,
    "transform": shot_transform,
    "versus2_Santa": lambda: shot_versus2("Santa", 9.4),
    "versus2_PumpGod": lambda: shot_versus2("PumpGod", 9.4, arms=(42, 96), boss_x=5.4),
}

for shot in [s for s in os.environ.get("MOG_SHOTS", ",".join(SHOTS)).split(",") if s]:
    SHOTS[shot]()
