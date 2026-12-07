"""Icônes finales des achats Robux (512 x 512, sans texte) à partir des rendus 3D de Blender.

1. blender -b assets/blender/wardrobe.blend --python tools/blender/render_store_outfits.py   (tenues Game Pass)
2. blender -b --factory-startup --python tools/blender/render_store_products.py            (produits)
3. py -3 tools/make_store_icons_v2.py

Entrée : assets/export/store_icons/raw/*.png (fond transparent). Sortie : assets/export/store_icons/*.png.
Le sujet tient dans le cercle central : Roblox affiche les icônes de Game Pass en rond.
Remplace les icônes provisoires de tools/make_store_icons.py (assets/export/icons/).
"""

import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "assets", "export", "store_icons", "raw")
OUT = os.path.join(HERE, "..", "assets", "export", "store_icons")
SIZE = 512
WORK = SIZE * 2  # suréchantillonnage, réduit à la fin

# nom -> (couleur principale, couleur d'accent, intensité des rayons 0-1, taille du sujet dans le cercle)
STYLE = {
    "CashSmall": ((40, 160, 80), (255, 215, 90), 0.35, 0.86),
    "CashMedium": ((30, 170, 95), (255, 215, 70), 0.55, 0.9),
    "CashLarge": ((20, 175, 110), (255, 200, 40), 0.85, 0.94),
    "MogSmall": ((215, 50, 70), (255, 150, 120), 0.35, 0.8),
    "MogMedium": ((225, 45, 70), (255, 170, 90), 0.55, 0.86),
    "MogLarge": ((235, 40, 60), (255, 200, 70), 0.85, 0.92),
    "MogBoostShort": ((245, 140, 25), (255, 235, 120), 0.6, 0.8),
    "MogBoostLong": ((70, 110, 250), (255, 200, 80), 0.75, 0.9),
    "BossWin": ((190, 30, 80), (255, 210, 70), 0.9, 0.88),
    "StarterPack": ((140, 80, 240), (255, 210, 80), 0.7, 0.86),
    "Pass_CosmicEmperor": ((80, 50, 210), (200, 170, 255), 0.7, 0.96),
    "Pass_EternalSun": ((240, 160, 40), (255, 245, 190), 0.9, 0.96),
    "Pass_GoldenTitan": ((230, 150, 20), (255, 225, 120), 0.85, 0.96),
    "Pass_GymDragon": ((30, 160, 80), (255, 140, 50), 0.75, 0.96),
    "Pass_InfernalDemon": ((210, 40, 25), (255, 160, 40), 0.8, 0.96),
    "Pass_MarbleStatue": ((120, 135, 165), (255, 230, 160), 0.6, 0.96),
    "Pass_MechaMogger": ((30, 150, 230), (120, 255, 255), 0.7, 0.96),
    "Pass_NeonPhantom": ((20, 170, 160), (255, 70, 210), 0.7, 0.96),
}


def mix(a, b, t):
    return tuple(int(x + (y - x) * t) for x, y in zip(a, b))


def radial(size, inner, outer, center=(0.5, 0.45)):
    """Dégradé radial (calculé en petit puis agrandi : assez lisse pour un fond)"""
    small = 128
    img = Image.new("RGB", (small, small))
    px = img.load()
    cx, cy = center[0] * small, center[1] * small
    for y in range(small):
        for x in range(small):
            d = min(math.hypot(x - cx, y - cy) / (small * 0.72), 1)
            px[x, y] = mix(inner, outer, d ** 1.3)
    return img.resize((size, size), Image.BICUBIC).filter(ImageFilter.GaussianBlur(size / 100))


def rays(size, color, strength, count=16, center=(0.5, 0.45)):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center[0] * size, center[1] * size
    R = size * 1.2
    for k in range(count):
        a0 = 2 * math.pi * k / count
        a1 = a0 + math.pi / count
        d.polygon([(cx, cy), (cx + R * math.cos(a0), cy + R * math.sin(a0)), (cx + R * math.cos(a1), cy + R * math.sin(a1))],
                  fill=(*color, int(70 * strength)))
    # Les rayons s'effacent vers les bords
    fade = Image.new("L", (size, size), 0)
    ImageDraw.Draw(fade).ellipse([cx - size * 0.55, cy - size * 0.55, cx + size * 0.55, cy + size * 0.55], fill=255)
    fade = fade.filter(ImageFilter.GaussianBlur(size * 0.12))
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), fade))
    return layer.filter(ImageFilter.GaussianBlur(size / 300))


def sparkle(d, x, y, r, color):
    pts = []
    for i in range(8):
        rr = r if i % 2 == 0 else r * 0.22
        a = -math.pi / 2 + i * math.pi / 4
        pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
    d.polygon(pts, fill=color)


def fit_subject(raw, box_size):
    bbox = raw.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    sub = raw.crop(bbox)
    scale = box_size / max(sub.size)
    return sub.resize((max(1, int(sub.width * scale)), max(1, int(sub.height * scale))), Image.LANCZOS)


def compose(name):
    main, accent, power, fill = STYLE[name]
    raw = Image.open(os.path.join(RAW, name + ".png")).convert("RGBA")
    S = WORK
    bg = radial(S, mix(main, (255, 255, 255), 0.28), mix(main, (10, 5, 20), 0.82)).convert("RGBA")
    bg.alpha_composite(rays(S, mix(accent, (255, 255, 255), 0.4), power))

    # Sujet : tient dans le cercle inscrit (diamètre 0,9 × la taille), un peu au-dessus du centre
    circle = S * 0.9
    sub = fit_subject(raw, circle * fill * (0.8 if name.startswith("Pass_") else 0.9))
    x = (S - sub.width) // 2
    y = int(S * 0.5 - sub.height * 0.5 + S * 0.01)
    alpha = sub.getchannel("A")

    # Halo coloré derrière le sujet
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    halo = Image.new("RGBA", sub.size, (*mix(accent, (255, 255, 255), 0.3), 0))
    halo.putalpha(alpha)
    glow.alpha_composite(halo, (x, y))
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.035))
    glow.putalpha(glow.getchannel("A").point(lambda v: min(255, int(v * 1.6))))
    bg.alpha_composite(glow)
    # Ombre portée au sol
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sw = sub.width * 0.72
    ImageDraw.Draw(shadow).ellipse([S / 2 - sw / 2, y + sub.height - S * 0.035, S / 2 + sw / 2, y + sub.height + S * 0.03],
                                   fill=(5, 0, 15, 150))
    bg.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(S * 0.02)))
    # Contour clair fin (détache le sujet du fond)
    rim = Image.new("RGBA", sub.size, (255, 255, 255, 0))
    rim.putalpha(alpha.filter(ImageFilter.MaxFilter(7)).point(lambda v: int(v * 0.55)))
    bg.alpha_composite(rim, (x, y))
    bg.alpha_composite(sub, (x, y))

    # Étincelles
    d = ImageDraw.Draw(bg)
    rnd = random.Random(name)
    for _ in range(int(4 + 6 * power)):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.3, 0.42) * S
        sparkle(d, S / 2 + r * math.cos(a), S * 0.47 + r * math.sin(a), rnd.uniform(0.012, 0.03) * S,
                (*mix(accent, (255, 255, 255), 0.6), 235))

    # Vignette douce
    vig = Image.new("L", (S, S), 0)
    ImageDraw.Draw(vig).ellipse([-S * 0.15, -S * 0.15, S * 1.15, S * 1.15], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(S * 0.12))
    dark = Image.new("RGBA", (S, S), (5, 0, 15, 255))
    dark.putalpha(ImageChops.invert(vig).point(lambda v: int(v * 0.7)))
    bg.alpha_composite(dark)

    final = bg.resize((SIZE, SIZE), Image.LANCZOS).convert("RGB")
    final.save(os.path.join(OUT, name + ".png"), optimize=True)
    return final


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    done = []
    for name in STYLE:
        if os.path.exists(os.path.join(RAW, name + ".png")):
            compose(name)
            done.append(name)
    print(len(done), "icônes :", ", ".join(done))
