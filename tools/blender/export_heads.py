"""Têtes féminines (chouchou à part) et coupes de cheveux seules, dans un petit fichier envoyé par Open Cloud.

    blender -b assets/blender/wardrobe.blend --python tools/blender/export_heads.py

Rien n'est enregistré dans le .blend. Sorties, dans assets/export/heads/ :
- MogLife_Heads.fbx : <Corps>_Head_Hair (coupe de base), <Corps>F_Head, <Corps>F_Head_Tie et <Corps>__<Coupe>__<Pièce> pour les 14 corps ;
- heads.json : taille et décalage (repère Roblox, studs) de chaque pièce.
Puis : tools/install_heads.luau dans Studio, et tools/update_head_offsets.py pour BodyPieces et StylePieces.
Sans texture : l'installation reprend celle de l'ancienne pièce (mêmes coordonnées sur le même atlas).
"""
import bpy, json, os

ROOT = r"C:\Users\antoi\Documents\MogLife"
D = os.path.join(ROOT, "tools", "blender")
OUT_HEADS = os.path.join(ROOT, "assets", "export", "heads")
os.makedirs(OUT_HEADS, exist_ok=True)

source = open(os.path.join(D, "build_style.py"), encoding="utf-8").read()
exec(compile(source.split("\natlas = paint_style_atlas()\n")[0], "build_style.py", "exec"), globals())

HAIRS = ["Banana", "Mullet", "Mohawk", "ShinyBald", "Pompadour", "Curly", "LongHair", "Bun", "Bob"]
plain = bpy.data.materials.new("Plain")
atlas = paint_style_atlas()
info, objs = {}, []


def record(obj, body, part):
    lo = [min(v.co[k] for v in obj.data.vertices) for k in range(3)]
    hi = [max(v.co[k] for v in obj.data.vertices) for k in range(3)]
    c = [(a + b) / 2 for a, b in zip(lo, hi)]
    roblox = (-c[0], c[2], c[1])
    pc = skeleton(body)["parts"][part.split("_")[0]]["center"]
    info[obj.name] = dict(size=[round(hi[0] - lo[0], 4), round(hi[2] - lo[2], 4), round(hi[1] - lo[1], 4)],
                          offset=[round(roblox[k] - pc[k], 3) for k in range(3)],
                          tris=sum(len(p.vertices) - 2 for p in obj.data.polygons))
    obj.data.materials.clear()
    obj.data.materials.append(plain)
    obj.location = (0, 0, 0)
    objs.append(obj)


for body in BODY_KEYS:
    # Avant les coupes : elles se moulent sur la tête, qui ne doit plus avoir le chouchou
    pieces = merge(build_body(body))
    for part in ("Head", "Head_Hair", "Head_Tie") if body.endswith("F") else ("Head_Hair",):
        record(pieces[part], body, part)
    g = geometry(body)
    g["stage"] = body
    builder = Builder("Heads_" + body, atlas)
    w = Wardrobe(builder)
    build_hair(w, g)
    for item, parts in w.items.items():
        if item in HAIRS:
            for part, obj in merge_item(body, item, parts, builder.mat, builder.col).items():
                # Corps masculins : seules les calottes ont changé
                if body.endswith("F") or part == "Head_" + SHADE:
                    record(obj, body, part)

for lc in bpy.context.view_layer.layer_collection.children:
    lc.hide_viewport = False
    lc.exclude = False
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for o in objs:
    o.hide_set(False)
    o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]
bpy.ops.export_scene.fbx(
    filepath=os.path.join(OUT_HEADS, "MogLife_Heads.fbx"), use_selection=True, object_types={"MESH"},
    axis_forward="-Z", axis_up="Y", apply_unit_scale=True, apply_scale_options="FBX_SCALE_ALL",
    mesh_smooth_type="FACE", path_mode="STRIP", embed_textures=False,
)
with open(os.path.join(OUT_HEADS, "heads.json"), "w", encoding="utf-8", newline="\n") as f:
    json.dump(info, f, indent=0, sort_keys=True)
print("HEADS", len(objs), "pièces, max triangles", max(v["tris"] for v in info.values()))
