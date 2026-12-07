"""Rendus des tenues Robux pour les icônes de la boutique (fond transparent, une image par tenue).

    blender -b assets/blender/wardrobe.blend --python tools/blender/render_store_outfits.py

Variables : MOG_LOOKS (défaut : les 8 tenues Game Pass), MOG_BODY (défaut : GodMogger), MOG_PX (défaut : 1024).
Sortie : assets/export/store_icons/raw/Pass_<tenue>.png, composées ensuite par tools/make_store_icons_v2.py.
"""
import bpy, os, math
from mathutils import Vector

ROOT = r"C:\Users\antoi\Documents\MogLife"
D = os.path.join(ROOT, "tools", "blender")
source = open(os.path.join(D, "build_style.py"), encoding="utf-8").read()
head = source.split("\natlas = paint_style_atlas()\n")[0]
exec(compile(head, "build_style.py", "exec"), globals())

PASSES = "CosmicEmperor,GoldenTitan,NeonPhantom,GymDragon,EternalSun,MechaMogger,MarbleStatue,InfernalDemon"
looks = [s for s in os.environ.get("MOG_LOOKS", PASSES).split(",") if s]
stage = os.environ.get("MOG_BODY", "GodMogger")
px = int(os.environ.get("MOG_PX", "1024"))
OUT = os.path.join(ROOT, "assets", "export", "store_icons", "raw")
ONLY_LOOKS = set(looks)

atlas = paint_style_atlas()
sources = {}
g = geometry(stage)
g["stage"] = stage
builder = Builder("Preview_" + stage, atlas)
w = Wardrobe(builder)
build_looks(w, stage, g)
for item, parts in w.items.items():
    for part, obj in merge_item(stage, item, parts, builder.mat, builder.col).items():
        sources[obj.name] = obj
for o in bpy.data.collections["Body_" + stage].objects:
    if o.type == "MESH":
        sources[o.name] = o

keep = set(sources.values())
for obj in list(bpy.context.scene.objects):
    if obj not in keep:
        bpy.data.objects.remove(obj, do_unlink=True)
for lc in bpy.context.view_layer.layer_collection.children:
    lc.exclude = False
for o in keep:
    o.hide_render = True

glow_mats = {}


def glow_material(color, strength=5.0):
    key = (tuple(round(c, 3) for c in color), strength)
    if key not in glow_mats:
        m = bpy.data.materials.new("IconGlow")
        m.use_nodes = True
        nodes = m.node_tree.nodes
        for n in list(nodes):
            if n.type == "BSDF_PRINCIPLED":
                nodes.remove(n)
        em = nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (*color, 1)
        em.inputs["Strength"].default_value = strength
        outn = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
        m.node_tree.links.new(em.outputs[0], outn.inputs[0])
        glow_mats[key] = m
    return glow_mats[key]


scene = bpy.context.scene
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
for attr, val in (("use_bloom", True), ("use_gtao", True), ("use_shadows", True), ("use_raytracing", True)):
    try:
        setattr(scene.eevee, attr, val)
    except AttributeError:
        pass
scene.render.film_transparent = True
scene.render.resolution_x = px
scene.render.resolution_y = px
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "AgX"
try:
    scene.view_settings.look = "AgX - Punchy"
except TypeError:
    pass
scene.world.color = (0.25, 0.22, 0.3)

# Lumières : clé chaude, contre-jour coloré (posé par tenue), remplissage doux
lights = {}
for name, loc, energy, size in (("Key", (-9, -14, 16), 4200, 9), ("Fill", (14, -10, 8), 1300, 14),
                                ("RimL", (-10, 12, 12), 5000, 5), ("RimR", (11, 11, 10), 5000, 5)):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.size = size
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    lo.rotation_euler = (Vector((0, 0, 4.5)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lo)
    lights[name] = ld

cam_data = bpy.data.cameras.new("IconCam")
cam_data.lens = 85
cam = bpy.data.objects.new("IconCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

for look in looks:
    made = []
    for name, src in sources.items():
        if name.startswith(stage + "__"):
            item = name.split("__")[1]
            if item not in (look + "Top", look + "Bottom"):
                continue
        elif name.startswith(stage + "_"):
            if any(t in name for t in ("_Top", "_Shorts", "_Hair")):
                continue
        else:
            continue
        o = src.copy()
        o.data = src.data.copy()
        scene.collection.objects.link(o)
        o.hide_render = False
        o.location = (0, 0, 0)
        if name.endswith(("_Glow", "_GlowDeco")):
            o.data.materials[0] = glow_material(GLOW_COLORS.get(look, (1, 0.6, 0.2)))
        elif name.endswith(("_GlowB", "_GlowBDeco")):
            o.data.materials[0] = glow_material(GLOW_COLORS_B.get(look, (1, 0.9, 0.6)))
        made.append(o)
    bpy.context.view_layer.update()
    # Cadrage : boîte de la tenue, plan buste-cuisses en trois quarts
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in made:
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
    height = hi.z - lo.z
    target = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + height * float(os.environ.get("MOG_AIM", "0.56"))))
    direction = Vector((0.62, -1, 0.14)).normalized()
    span = height * float(os.environ.get("MOG_SPAN", "1.1"))
    dist = span / (2 * math.tan(cam_data.angle / 2))
    cam.location = target + direction * dist
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    rim = GLOW_COLORS.get(look, (1, 0.8, 0.5))
    rim_b = GLOW_COLORS_B.get(look, rim)
    lights["RimL"].color = rim
    lights["RimR"].color = rim_b
    scene.render.filepath = os.path.join(OUT, "Pass_" + look + ".png")
    bpy.ops.render.render(write_still=True)
    print("Icon render:", scene.render.filepath)
    for o in made:
        bpy.data.objects.remove(o, do_unlink=True)
