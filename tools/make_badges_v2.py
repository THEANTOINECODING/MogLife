"""Badges des boss avec leur portrait 3D (512 x 512, sans texte, médaillon rond).

1. blender -b --factory-startup --python tools/blender/render_boss_portraits.py
2. py -3 tools/make_badges_v2.py

Entrée : assets/export/badges/raw/Boss_<id>.png. Sortie : assets/export/badges/Boss_<id>.png (6 boss de stade) et
Season_<id>.png (3 boss de Noël), à téléverser comme images de badges dans le Creator Hub (Engagement → Badges).
Les autres badges (stades, Ascension, premier S) restent ceux du commit b1dae3c.
"""

import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
DIR = os.path.join(HERE, "..", "assets", "export", "badges")
SIZE = 512
S = SIZE * 2

# id -> (nom du fichier de sortie, couleur du fond, couleur de l'anneau)
BADGES = {
    "Kevin": ("Boss_Kevin", (110, 140, 220), (205, 140, 70)),
    "Brayan": ("Boss_Brayan", (240, 150, 50), (205, 140, 70)),
    "CoachTurbo": ("Boss_CoachTurbo", (220, 60, 60), (190, 200, 215)),
    "NoLegs": ("Boss_NoLegs", (60, 170, 120), (190, 200, 215)),
    "BlockKing": ("Boss_BlockKing", (130, 70, 200), (255, 205, 60)),
    "PumpGod": ("Boss_PumpGod", (255, 170, 40), (255, 225, 110)),
    "ElfChief": ("Season_ElfChief", (40, 160, 80), (230, 60, 60)),
    "Reindeer": ("Season_Reindeer", (70, 140, 230), (230, 60, 60)),
    "Santa": ("Season_Santa", (200, 30, 50), (255, 215, 90)),
}


def mix(a, b, t):
    return tuple(int(x + (y - x) * t) for x, y in zip(a, b))


def disc_mask(size, inset):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).ellipse([inset, inset, size - inset, size - inset], fill=255)
    return m


def background(color):
    small = 128
    img = Image.new("RGB", (small, small))
    px = img.load()
    for y in range(small):
        for x in range(small):
            d = min(math.hypot(x - small / 2, y - small * 0.42) / (small * 0.6), 1)
            px[x, y] = mix(mix(color, (255, 255, 255), 0.35), mix(color, (10, 5, 25), 0.7), d)
    bg = img.resize((S, S), Image.BICUBIC).convert("RGBA")
    rays = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(rays)
    cx, cy = S / 2, S * 0.42
    for k in range(18):
        a0 = 2 * math.pi * k / 18
        a1 = a0 + math.pi / 18
        d.polygon([(cx, cy), (cx + S * math.cos(a0), cy + S * math.sin(a0)), (cx + S * math.cos(a1), cy + S * math.sin(a1))],
                  fill=(255, 255, 255, 34))
    bg.alpha_composite(rays)
    return bg


def ring(color):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    w = int(S * 0.045)
    dark = mix(color, (40, 20, 0), 0.45)
    light = mix(color, (255, 255, 255), 0.45)
    d.ellipse([S * 0.02, S * 0.02, S * 0.98, S * 0.98], outline=dark + (255,), width=w + 10)
    d.ellipse([S * 0.025, S * 0.025, S * 0.975, S * 0.975], outline=color + (255,), width=w)
    d.ellipse([S * 0.03, S * 0.03, S * 0.97, S * 0.97], outline=light + (255,), width=6)
    inner = S * 0.02 + w + 4
    d.ellipse([inner, inner, S - inner, S - inner], outline=dark + (255,), width=8)
    # Petites étoiles sur l'anneau
    for k in range(4):
        a = -math.pi / 2 + k * math.pi / 2 + math.pi / 4
        r = S * 0.475
        x, y = S / 2 + r * math.cos(a), S / 2 + r * math.sin(a)
        pts = []
        for i in range(10):
            rr = S * 0.022 if i % 2 == 0 else S * 0.009
            b = -math.pi / 2 + i * math.pi / 5
            pts.append((x + rr * math.cos(b), y + rr * math.sin(b)))
        d.polygon(pts, fill=light + (255,))
    return layer


def compose(boss):
    name, color, ring_color = BADGES[boss]
    raw = Image.open(os.path.join(DIR, "raw", f"Boss_{boss}.png")).convert("RGBA").resize((S, S), Image.LANCZOS)
    art = background(color)
    # Ombre douce du portrait, puis le portrait
    shadow = Image.new("RGBA", (S, S), (10, 0, 25, 0))
    shadow.putalpha(raw.getchannel("A").filter(ImageFilter.GaussianBlur(S * 0.02)).point(lambda v: int(v * 0.6)))
    art.alpha_composite(shadow, (int(S * 0.012), int(S * 0.02)))
    edge = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    edge.putalpha(raw.getchannel("A").filter(ImageFilter.MaxFilter(9)).point(lambda v: int(v * 0.5)))
    art.alpha_composite(edge)
    art.alpha_composite(raw)
    # Vignette intérieure
    vig = disc_mask(S, int(S * 0.05)).filter(ImageFilter.GaussianBlur(S * 0.06))
    dark = Image.new("RGBA", (S, S), (10, 0, 25, 255))
    dark.putalpha(ImageChops.invert(vig).point(lambda v: int(v * 0.55)))
    art.alpha_composite(dark)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(art, (0, 0), disc_mask(S, int(S * 0.04)))
    out.alpha_composite(ring(ring_color))
    out.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(DIR, name + ".png"), optimize=True)


if __name__ == "__main__":
    for boss in BADGES:
        compose(boss)
    print(len(BADGES), "badges de boss refaits")
