"""
Construit les décors de SWOLE POLE, le village de Noël (D140), et les exporte pour Roblox Studio :
- assets/export/props/Props_Season.fbx       : un objet = un MeshPart
- assets/export/props/Season_Palette.png     : la palette (commune + cases de Noël)
- assets/export/props/season_manifest.json   : position de chaque pièce dans le repère du village (centre, bas) et
  les cotes (LAYOUT), lues par tools/seasons/christmas.py
Dans Blender : exec(open(r"...\tools\blender\export_season.py", encoding="utf-8").read())
Import dans Studio : Props_Season.fbx puis tools/install_props.luau.
"""
import bpy, bmesh, json, os

D = r"C:\Users\antoi\Documents\MogLife\tools\blender"
OUT = r"C:\Users\antoi\Documents\MogLife\assets\export\props"

ns = {}
exec(open(os.path.join(D, "props_lib.py"), encoding="utf-8").read(), ns)
exec(open(os.path.join(D, "props_season.py"), encoding="utf-8").read(), ns)

pal = ns["build_palette"]()
pal.name = "Season"
ns["season_palette"](pal)
P = ns["Props"](pal, "Props_Season", spacing=60, columns=6, mirror_x=True)
P.clear()
ns["build_season"](P)

exec(open(os.path.join(D, "coplanar_fix.py"), encoding="utf-8").read(), ns)
print("faces superposées séparées :", ns["separate_coplanar"](list(P.col.objects)))
for obj in P.col.objects:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    bm.to_mesh(obj.data)
    bm.free()

with open(os.path.join(OUT, "season_manifest.json"), "w", encoding="utf-8") as f:
    json.dump({"pieces": P.meta, "layout": ns["LAYOUT"]}, f, indent=1, sort_keys=True)
img = bpy.data.images.get("Season_Palette")
img.filepath_raw = os.path.join(OUT, "Season_Palette.png")
img.file_format = "PNG"
img.save()

if not os.environ.get("MOG_NO_EXPORT"):
    path = os.path.join(OUT, "Props_Season.fbx")
    count = ns["export_fbx"](["Props_Season"], path)
    print(f"{count} pièces exportées dans {path} ({os.path.getsize(path) // 1024} Ko)")
print("\n".join(P.report))
