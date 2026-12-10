"""Badges (512 x 512, médaillon rond, sans texte) à partir des bustes 3D du jeu. Remplace make_badges_v2.py.

1. blender -b assets/blender/wardrobe.blend --python tools/blender/render_page_art.py   (plans hero_bust, bust_<boss>)
2. py -3 tools/make_badges_v3.py

Entrée : assets/export/badges/raw/Bust_<id>.png. Sortie : assets/export/badges/ :
  Boss_<id>.png (6 boss de stade), Season_<id>.png (3 boss de Noël), Stage_GodMogger.png, Ascension_1…10.png, FirstS.png.
Style de l'interface du jeu : fond à rayons, trame de points, contour d'encre épais, anneau bordé d'encre.
"""

import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

from make_page_art import CREAM, GOLD, INK, WHITE, glow, halftone, mix, outlined, radial, rays, sparkle

HERE = os.path.dirname(os.path.abspath(__file__))
DIR = os.path.join(HERE, "..", "assets", "export", "badges")
SIZE = 512
S = SIZE * 2

# Boss : (fichier de sortie, fond, anneau)
BOSSES = {
    "Kevin": ("Boss_Kevin", (110, 140, 230), (215, 145, 75)),
    "Brayan": ("Boss_Brayan", (250, 150, 50), (215, 145, 75)),
    "CoachTurbo": ("Boss_CoachTurbo", (230, 60, 70), (200, 210, 225)),
    "NoLegs": ("Boss_NoLegs", (50, 180, 130), (200, 210, 225)),
    "BlockKing": ("Boss_BlockKing", (140, 70, 220), GOLD),
    "PumpGod": ("Boss_PumpGod", (255, 160, 40), GOLD),
    "ElfChief": ("Season_ElfChief", (40, 170, 90), (230, 60, 60)),
    "Reindeer": ("Season_Reindeer", (70, 140, 240), (230, 60, 60)),
    "Santa": ("Season_Santa", (210, 35, 55), GOLD),
}
# Anneaux des 10 crans d'Ascension : bronze, argent, or, puis de plus en plus précieux
ASCENSION_RINGS = [
    (205, 130, 70), (200, 210, 225), GOLD, (90, 220, 200), (90, 160, 255),
    (180, 110, 255), (255, 110, 200), (255, 80, 80), (255, 245, 200), (255, 255, 255),
]


def disc(inset):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).ellipse([inset, inset, S - inset, S - inset], fill=255)
    return m


def ring(color, pips=0):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    outer, width = S * 0.015, S * 0.075
    d.ellipse([outer, outer, S - outer, S - outer], fill=(*INK, 255))
    d.ellipse([outer + 10, outer + 10, S - outer - 10, S - outer - 10], fill=(*color, 255))
    # Reflet clair en haut de l'anneau
    shine = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shine).ellipse([outer + 22, outer + 14, S - outer - 22, S * 0.6], fill=110)
    light = Image.new("RGBA", (S, S), (*WHITE, 0))
    light.putalpha(shine.filter(ImageFilter.GaussianBlur(14)))
    band = Image.new("L", (S, S), 0)
    ImageDraw.Draw(band).ellipse([outer + 10, outer + 10, S - outer - 10, S - outer - 10], fill=255)
    ImageDraw.Draw(band).ellipse([outer + width, outer + width, S - outer - width, S - outer - width], fill=0)
    light.putalpha(ImageChops.multiply(light.getchannel("A"), band))
    layer.alpha_composite(light)
    inner = outer + width
    d.ellipse([inner - 10, inner - 10, S - inner + 10, S - inner + 10], fill=(*INK, 255))
    hole = disc(int(inner))
    layer.putalpha(ImageChops.subtract(layer.getchannel("A"), hole))
    # Points (crans d'Ascension) sur le bas de l'anneau
    d = ImageDraw.Draw(layer)
    r_track = S / 2 - outer - width / 2
    for i in range(pips):
        a = math.radians(90 + (i - (pips - 1) / 2) * 13)
        x, y = S / 2 + r_track * math.cos(a), S / 2 + r_track * math.sin(a)
        r = width * 0.34
        d.ellipse([x - r - 5, y - r - 5, x + r + 5, y + r + 5], fill=(*INK, 255))
        d.ellipse([x - r, y - r, x + r, y + r], fill=(*mix(GOLD, WHITE, 0.25), 255))
    return layer


def medallion(subject_name, color, ring_color, pips=0, halo=False, star=False, subject_scale=0.98, lift=0.0):
    art = radial(S, S, mix(color, WHITE, 0.3), mix(color, (10, 4, 24), 0.75), center=(0.5, 0.4))
    art.alpha_composite(rays(S, S, CREAM, 60, count=16, center=(0.5, 0.4)))
    halftone(art, (0, 1), 26, 8, WHITE, 55)
    halftone(art, (1, 0), 26, 8, WHITE, 55)
    if star:
        burst = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        pts = []
        for i in range(20):
            r = S * (0.44 if i % 2 == 0 else 0.2)
            a = -math.pi / 2 + i * math.pi / 10
            pts.append((S / 2 + r * math.cos(a), S * 0.44 + r * math.sin(a)))
        ImageDraw.Draw(burst).polygon(pts, fill=(*GOLD, 255), outline=(*INK, 255), width=10)
        art.alpha_composite(burst)
    art.alpha_composite(glow(S, S, S * 0.5, S * 0.42, S * 0.3, mix(color, WHITE, 0.6), 160))
    raw = Image.open(os.path.join(DIR, "raw", subject_name + ".png")).convert("RGBA")
    raw = raw.resize((int(S * subject_scale), int(S * subject_scale)), Image.LANCZOS)
    sub, pad = outlined(raw, 9)
    x = (S - sub.width) // 2
    y = (S - sub.height) // 2 + int(S * (0.04 - lift))
    if halo:
        d = ImageDraw.Draw(art)
        cx, cy, rx, ry = S * 0.5, S * 0.27, S * 0.15, S * 0.045
        d.ellipse([cx - rx - 8, cy - ry - 8, cx + rx + 8, cy + ry + 8], outline=(*INK, 255), width=34)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=(*mix(GOLD, WHITE, 0.3), 255), width=20)
        art.alpha_composite(glow(S, S, cx, cy, S * 0.2, GOLD, 120))
    art.alpha_composite(sub, (x, y))
    d = ImageDraw.Draw(art)
    for sx, sy, r in ((0.2, 0.2, 26), (0.82, 0.24, 30), (0.16, 0.62, 18), (0.86, 0.66, 20)):
        sparkle(d, S * sx, S * sy, r, (*mix(GOLD, WHITE, 0.5), 255))
    # Vignette intérieure
    vig = disc(int(S * 0.06)).filter(ImageFilter.GaussianBlur(S * 0.06))
    dark = Image.new("RGBA", (S, S), (10, 0, 25, 255))
    dark.putalpha(ImageChops.invert(vig).point(lambda v: int(v * 0.5)))
    art.alpha_composite(dark)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(art, (0, 0), disc(int(S * 0.05)))
    out.alpha_composite(ring(ring_color, pips))
    return out.resize((SIZE, SIZE), Image.LANCZOS)


def save(img, name):
    img.save(os.path.join(DIR, name + ".png"), optimize=True)


if __name__ == "__main__":
    made = []
    for boss, (name, color, ring_color) in BOSSES.items():
        save(medallion("Bust_" + boss, color, ring_color), name)
        made.append(name)
    save(medallion("Bust_GodMogger", (150, 60, 220), GOLD, subject_scale=1.0), "Stage_GodMogger")
    made.append("Stage_GodMogger")
    for n in range(1, 11):
        color = mix((120, 60, 220), (255, 190, 60), (n - 1) / 9)
        save(medallion("Bust_GodMogger", color, ASCENSION_RINGS[n - 1], pips=n, halo=True, subject_scale=0.9,
                       lift=-0.03), f"Ascension_{n}")
        made.append(f"Ascension_{n}")
    save(medallion("Bust_GodMogger", (50, 170, 100), GOLD, star=True, subject_scale=0.94), "FirstS")
    made.append("FirstS")
    print(len(made), "badges :", ", ".join(made))
