"""Portraits des boss (buste en trois quarts, fond transparent) pour les badges et la page du jeu.

    blender -b --factory-startup --python tools/blender/render_boss_portraits.py

Entrée : assets/export/Boss_<id>_Rig.fbx et Boss_<id>_texture.png (modèles du jeu).
Sortie : assets/export/badges/raw/Boss_<id>.png, composés ensuite par tools/make_badges_v2.py.
Variables : MOG_BOSSES (défaut : les 9 boss), MOG_PX (défaut : 1024).
"""
import bpy, os, math
from mathutils import Vector

ROOT = r"C:\Users\antoi\Documents\MogLife"
EXPORT = os.path.join(ROOT, "assets", "export")
OUT = os.path.join(EXPORT, "badges", "raw")
os.makedirs(OUT, exist_ok=True)
BOSSES = "Kevin,Brayan,CoachTurbo,NoLegs,BlockKing,PumpGod,ElfChief,Reindeer,Santa"
bosses = [b for b in os.environ.get("MOG_BOSSES", BOSSES).split(",") if b]
px = int(os.environ.get("MOG_PX", "1024"))
# Part de la hauteur visée (buste) et largeur du cadre ; Mr. No-Legs n'a pas de jambes, il est cadré plus large
FRAME = {"NoLegs": (0.78, 0.5), "Reindeer": (0.7, 0.5), "Santa": (0.77, 0.5), "ElfChief": (0.78, 0.5), "Kevin": (0.8, 0.45), "PumpGod": (0.62, 1.05, 0.12)}

scene = bpy.context.scene
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
scene.render.resolution_x = px
scene.render.resolution_y = px
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
scene.view_settings.exposure = -0.2
scene.world.color = (0.35, 0.33, 0.4)

for o in list(scene.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for name, loc, energy, size in (("Key", (-5, -7, 8), 1500, 4), ("Fill", (7, -5, 3), 450, 6), ("Rim", (2, 7, 6), 1800, 3)):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.size = size
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    lo.rotation_euler = (Vector((0, 0, 1.5)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lo)
cam_data = bpy.data.cameras.new("PortraitCam")
cam_data.lens = 85
cam = bpy.data.objects.new("PortraitCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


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


for boss in bosses:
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
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in meshes:
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
    size = hi - lo
    # Le modèle regarde vers -Y ou +Y selon l'export : on vise la face la plus « avant » (celle du visage)
    frame = FRAME.get(boss, (0.83, 0.42))
    aim, span = frame[0], frame[1]
    lift = frame[2] if len(frame) > 2 else 0.05
    up_axis = 2 if size.z >= size.y else 1
    height = size[up_axis]
    target = (lo + hi) / 2
    head = None
    for arm in (o for o in new if o.type == "ARMATURE"):
        bone = next((b for b in arm.data.bones if b.name.lower().endswith("head")), None)
        if bone:
            head = arm.matrix_world @ bone.head_local
    if head is not None and up_axis == 2:
        # Visée : un peu sous la tête (buste), centrée sur elle
        target = Vector((head.x, head.y, lo.z + height * aim))
        direction = Vector((0.35, -1, lift)).normalized()
    elif up_axis == 2:
        target.z = lo.z + height * aim
        direction = Vector((0.35, -1, lift)).normalized()
    else:
        target.y = lo.y + height * aim
        direction = Vector((0.45, 0.1, 1)).normalized()
    dist = height * span / (2 * math.tan(cam_data.angle / 2))
    cam.location = target + direction * dist
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Z" if up_axis == 2 else "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, f"Boss_{boss}.png")
    bpy.ops.render.render(write_still=True)
    print("Portrait:", boss, "size", tuple(round(v, 2) for v in size))
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
