"""Reporte les décalages de assets/export/heads/heads.json (export_heads.py) dans BodyPieces.luau et StylePieces.luau.

    python tools/update_head_offsets.py

Seules les lignes des pièces exportées changent ; la pièce Head_Tie est ajoutée après Head_Hair si elle manque.
"""
import io, json, os, re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CONFIG = os.path.join(ROOT, "src", "shared", "Config")
info = json.load(open(os.path.join(ROOT, "assets", "export", "heads", "heads.json"), encoding="utf-8"))


def vector(name):
    x, y, z = info[name]["offset"]
    return f"Vector3.new({x:g}, {y:g}, {z:g})"


def update(file, style):
    path = os.path.join(CONFIG, file)
    body = item = None
    out, used = [], set()
    for line in io.open(path, encoding="utf-8").read().split("\n"):
        if m := re.match(r"^\t(\w+) = \{", line):
            body = m[1]
        elif style and (m := re.match(r"^\t\t(\w+) = \{", line)):
            item = m[1]
        elif m := re.match(r"^(\t+)(\w+) = Vector3", line):
            name = f"{body}__{item}__{m[2]}" if style else f"{body}_{m[2]}"
            if m[2] == "Head_Tie":
                continue  # remise à sa place juste après Head_Hair
            if style and item in ("Mohawk", "ShinyBald") and m[2] == "Head_Skin":
                continue  # calotte retirée : le crâne rasé est la tête elle-même
            if name in info:
                line = f"{m[1]}{m[2]} = {vector(name)},"
                used.add(name)
            if not style and m[2] == "Head_Hair" and f"{body}_Head_Tie" in info:
                out.append(line)
                line = f"{m[1]}Head_Tie = {vector(body + '_Head_Tie')},"
                used.add(f"{body}_Head_Tie")
        out.append(line)
    io.open(path, "w", encoding="utf-8", newline="\n").write("\n".join(out))
    return used


done = update("BodyPieces.luau", False) | update("StylePieces.luau", True)
print(len(done), "décalages reportés sur", len(info), "; oubliés :", sorted(set(info) - done))
