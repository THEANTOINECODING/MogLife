"""Icône et vignettes de la page du jeu (sans texte), à partir des rendus 3D de Blender.

1. blender -b assets/blender/wardrobe.blend --python tools/blender/render_page_art.py
2. py -3 tools/make_page_art.py

Entrée : assets/export/page/raw/*.png (fond transparent). Sortie : assets/export/page/
  icon_godmogger.png (512 x 512) ; thumb_progression.png, thumb_versus_pumpgod.png, thumb_versus_santa.png (1920 x 1080).
Style de l'interface du jeu : fonds violets à rayons, contour d'encre épais (Ui.Ink), or, effets de BD.
"""

import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "assets", "export", "page", "raw")
OUT = os.path.join(HERE, "..", "assets", "export", "page")
INK = (29, 20, 48)
GOLD = (255, 205, 70)
CREAM = (255, 236, 200)
WHITE = (255, 255, 255)


def mix(a, b, t):
    return tuple(int(x + (y - x) * t) for x, y in zip(a, b))


def radial(w, h, inner, outer, center=(0.5, 0.45), reach=0.75):
    small_w, small_h = 160, max(1, int(160 * h / w))
    img = Image.new("RGB", (small_w, small_h))
    px = img.load()
    cx, cy = center[0] * small_w, center[1] * small_h
    for y in range(small_h):
        for x in range(small_w):
            d = min(math.hypot(x - cx, y - cy) / (small_w * reach), 1)
            px[x, y] = mix(inner, outer, d ** 1.25)
    return img.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(w / 160)).convert("RGBA")


def rays(w, h, color, alpha, count=18, center=(0.5, 0.45), turn=0.0, fade=0.6):
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center[0] * w, center[1] * h
    R = max(w, h) * 1.5
    for k in range(count):
        a0 = 2 * math.pi * k / count + turn
        a1 = a0 + math.pi / count
        d.polygon([(cx, cy), (cx + R * math.cos(a0), cy + R * math.sin(a0)), (cx + R * math.cos(a1), cy + R * math.sin(a1))],
                  fill=(*color, alpha))
    mask = Image.new("L", (w, h), 0)
    r = max(w, h) * fade
    ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(max(w, h) * 0.12))
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
    return layer


def glow(w, h, x, y, radius, color, strength=200):
    layer = Image.new("RGBA", (w, h), (*color, 0))
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([x - radius, y - radius, x + radius, y + radius], fill=strength)
    layer.putalpha(m.filter(ImageFilter.GaussianBlur(radius * 0.45)))
    return layer


def halftone(img, corner, spacing, radius, color, alpha):
    """Trame de points de BD qui s'efface depuis un coin"""
    w, h = img.size
    d = ImageDraw.Draw(img)
    cx, cy = corner[0] * w, corner[1] * h
    reach = max(w, h) * 0.45
    for gy in range(0, h + spacing, spacing):
        for gx in range(0, w + spacing, spacing):
            f = 1 - math.hypot(gx - cx, gy - cy) / reach
            if f > 0.05:
                r = radius * f
                d.ellipse([gx - r, gy - r, gx + r, gy + r], fill=(*color, alpha))


def outlined(sub, ink, gold=None):
    """Sujet avec un contour d'encre épais (et un liseré doré fin entre les deux)"""
    pad = ink + 4
    big = Image.new("RGBA", (sub.width + 2 * pad, sub.height + 2 * pad), (0, 0, 0, 0))
    alpha = Image.new("L", big.size, 0)
    alpha.paste(sub.getchannel("A").point(lambda v: 255 if v > 40 else 0), (pad, pad))
    ink_mask = alpha.filter(ImageFilter.MaxFilter(ink * 2 + 1)).filter(ImageFilter.GaussianBlur(1.2))
    layer = Image.new("RGBA", big.size, (*INK, 255))
    layer.putalpha(ink_mask)
    big.alpha_composite(layer)
    if gold:
        g = Image.new("RGBA", big.size, (*GOLD, 255))
        g.putalpha(alpha.filter(ImageFilter.MaxFilter(gold * 2 + 1)))
        big.alpha_composite(g)
    big.alpha_composite(sub, (pad, pad))
    return big, pad


def fit(raw, max_w, max_h):
    bbox = raw.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    sub = raw.crop(bbox)
    scale = min(max_w / sub.width, max_h / sub.height)
    return sub.resize((max(1, int(sub.width * scale)), max(1, int(sub.height * scale))), Image.LANCZOS)


def sparkle(d, x, y, r, color):
    pts = []
    for i in range(8):
        rr = r if i % 2 == 0 else r * 0.22
        a = -math.pi / 2 + i * math.pi / 4
        pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
    d.polygon(pts, fill=color)


def sweat(img, x, y, size, angle):
    """Grosse goutte de sueur de BD (contour d'encre, reflet), pointe vers le haut puis tournée de angle degrés"""
    s = int(size * 2.2)
    drop = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(drop)
    c = s / 2
    r = size * 0.42
    pts = [(c, c - size * 0.62)]
    for k in range(0, 181, 10):
        a = math.radians(k)
        pts.append((c + r * math.cos(a), c + size * 0.12 + r * math.sin(a)))
    pts.append((c, c - size * 0.62))
    outline_w = max(2, int(size * 0.09))
    d.polygon(pts, fill=(*INK, 255))
    inner = [(c + (px - c) * 0.8, c + size * 0.03 + (py - c) * 0.8) for px, py in pts]
    d.polygon(inner, fill=(130, 205, 255, 255))
    d.ellipse([c - r * 0.45, c - size * 0.05, c - r * 0.05, c + size * 0.25], fill=(235, 250, 255, 255))
    del outline_w
    drop = drop.rotate(angle, resample=Image.BICUBIC, expand=False)
    img.alpha_composite(drop, (int(x - c), int(y - c)))


def bolt(img, p0, p1, width, color, ink, zig=6, seed=1):
    """Éclair en zigzag de p0 à p1 (contour d'encre)"""
    rnd = random.Random(seed)
    (x0, y0), (x1, y1) = p0, p1
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    spine = []
    for i in range(zig + 1):
        t = i / zig
        off = 0 if i in (0, zig) else (width * 1.6 if i % 2 else -width * 1.6) * rnd.uniform(0.7, 1.2)
        spine.append((x0 + dx * t + nx * off, y0 + dy * t + ny * off))
    left, right = [], []
    for i, (x, y) in enumerate(spine):
        wi = width * (1 - i / (zig + 1) * 0.8)
        left.append((x + nx * wi, y + ny * wi))
        right.append((x - nx * wi, y - ny * wi))
    poly = left + right[::-1]
    d = ImageDraw.Draw(img)
    d.polygon(poly, fill=(*color, 255), outline=(*ink, 255), width=ink and max(3, int(width * 0.35)) or 0)


def burst(img, cx, cy, r_out, r_in, points, color, ink_w, rotate=0.0):
    pts = []
    for i in range(points * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rotate + i * math.pi / points
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d = ImageDraw.Draw(img)
    d.polygon(pts, fill=(*color, 255), outline=(*INK, 255), width=ink_w)


def impact_lines(img, cx, cy, r0, r1, count, color, width, seed=3, spread=(0, 2 * math.pi)):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        a = rnd.uniform(*spread)
        a0 = r0 * rnd.uniform(0.95, 1.1)
        a1 = r1 * rnd.uniform(0.8, 1.05)
        d.line([(cx + a0 * math.cos(a), cy + a0 * math.sin(a)), (cx + a1 * math.cos(a), cy + a1 * math.sin(a))],
               fill=(*color, 255), width=width)


def vignette(img, strength=0.65):
    w, h = img.size
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([-w * 0.12, -h * 0.15, w * 1.12, h * 1.15], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(max(w, h) * 0.1))
    dark = Image.new("RGBA", (w, h), (8, 2, 20, 255))
    dark.putalpha(ImageChops.invert(m).point(lambda v: int(v * strength)))
    img.alpha_composite(dark)


# ------------------------------------------------------------------------------------------------ icône (512 x 512)
def icon():
    S = 1024
    img = radial(S, S, (210, 70, 190), (36, 12, 72), center=(0.5, 0.38))
    img.alpha_composite(rays(S, S, CREAM, 70, count=16, center=(0.5, 0.38)))
    img.alpha_composite(glow(S, S, S * 0.5, S * 0.42, S * 0.32, GOLD, 210))
    halftone(img, (0, 1), 26, 8, WHITE, 60)
    halftone(img, (1, 0), 26, 8, WHITE, 60)
    hero = Image.open(os.path.join(RAW, "icon_hero.png")).convert("RGBA")
    sub = fit(hero, S * 1.02, S * 0.86)
    sub, pad = outlined(sub, 9, gold=None)
    x = (S - sub.width) // 2
    y = S - sub.height + pad + int(S * 0.02)  # coupé en bas (plan taille)
    # Traits de force autour des biceps, puis le héros
    impact_lines(img, S * 0.5, S * 0.42, S * 0.42, S * 0.56, 22, WHITE, 7, seed=4)
    img.alpha_composite(sub, (x, y))
    # Sueur qui gicle du front, étincelles
    sweat(img, S * 0.34, S * 0.3, 74, 28)
    sweat(img, S * 0.66, S * 0.27, 64, -30)
    sweat(img, S * 0.27, S * 0.43, 50, 50)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.12, 0.18, 34), (0.88, 0.2, 40), (0.1, 0.5, 22), (0.9, 0.52, 26), (0.5, 0.08, 28)):
        sparkle(d, S * sx, S * sy, r, (*mix(GOLD, WHITE, 0.5), 255))
    vignette(img, 0.55)
    final = img.resize((512, 512), Image.LANCZOS).convert("RGB")
    final.save(os.path.join(OUT, "icon_godmogger.png"), optimize=True)


# --------------------------------------------------------------------------------------------- vignettes 1920 x 1080
W, H = 1920, 1080


def thumb_progression():
    img = radial(W, H, (200, 70, 180), (32, 10, 66), center=(0.78, 0.42), reach=0.8)
    img.alpha_composite(rays(W, H, CREAM, 60, count=22, center=(0.8, 0.42), fade=0.75))
    halftone(img, (0, 1), 30, 9, WHITE, 55)
    # Grande flèche dorée qui monte vers le GOD MOGGER
    arrow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(arrow)
    pts = [(80, 930), (1400, 430), (1370, 330), (1700, 360), (1520, 620), (1470, 540), (150, 1040)]
    d.polygon(pts, fill=(*GOLD, 255), outline=(*INK, 255), width=12)
    arrow.putalpha(arrow.getchannel("A").point(lambda v: int(v * 0.9)))
    img.alpha_composite(arrow)
    img.alpha_composite(glow(W, H, W * 0.8, H * 0.45, 380, GOLD, 200))
    line = Image.open(os.path.join(RAW, "lineup.png")).convert("RGBA")
    sub = fit(line, W * 0.94, H * 0.8)
    sub, pad = outlined(sub, 8)
    x = (W - sub.width) // 2
    y = H - sub.height - 30 + pad
    img.alpha_composite(sub, (x, y))
    # Sueur du Normie (à gauche) ; étincelles autour du GOD MOGGER (à droite)
    sweat(img, x + sub.width * 0.075, y + sub.height * 0.2, 46, -25)
    sweat(img, x + sub.width * 0.005, y + sub.height * 0.24, 38, 35)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.7, 0.12, 40), (0.95, 0.18, 46), (0.66, 0.4, 24), (0.97, 0.5, 30), (0.84, 0.06, 26)):
        sparkle(d, W * sx, H * sy, r, (*mix(GOLD, WHITE, 0.5), 255))
    vignette(img, 0.5)
    img.convert("RGB").save(os.path.join(OUT, "thumb_progression.png"), optimize=True)


def thumb_versus(raw_name, out_name, right_inner, right_outer, accent, snow=False):
    # Fond coupé en diagonale : violet à gauche (le joueur), couleurs du boss à droite
    left = radial(W, H, (200, 70, 180), (32, 10, 66), center=(0.25, 0.45), reach=0.7)
    right = radial(W, H, right_inner, right_outer, center=(0.75, 0.45), reach=0.7)
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(W * 0.58, 0), (W, 0), (W, H), (W * 0.42, H)], fill=255)
    img = left.copy()
    img.paste(right, (0, 0), mask)
    img.alpha_composite(rays(W, H, CREAM, 55, count=24, center=(0.5, 0.45), fade=0.8))
    halftone(img, (0, 0), 30, 9, WHITE, 50)
    halftone(img, (1, 1), 30, 9, WHITE, 50)
    # Choc au centre : étoile dorée et éclairs
    burst(img, W * 0.5, H * 0.3, 300, 170, 12, GOLD, 10, rotate=0.1)
    burst(img, W * 0.5, H * 0.3, 190, 110, 12, mix(GOLD, WHITE, 0.55), 0, rotate=0.35)
    bolt(img, (W * 0.5, -20), (W * 0.47, H * 0.42), 34, mix(GOLD, WHITE, 0.3), INK, zig=5, seed=2)
    bolt(img, (W * 0.5, H * 0.42), (W * 0.54, H + 30), 34, mix(GOLD, WHITE, 0.3), INK, zig=5, seed=7)
    img.alpha_composite(glow(W, H, W * 0.24, H * 0.45, 360, (255, 120, 220), 150))
    img.alpha_composite(glow(W, H, W * 0.76, H * 0.45, 360, accent, 150))
    if snow:
        rnd = random.Random(12)
        d = ImageDraw.Draw(img)
        for _ in range(140):
            x, y, r = rnd.uniform(0, W), rnd.uniform(0, H), rnd.uniform(3, 11)
            d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, rnd.randint(150, 235)))
    pair = Image.open(os.path.join(RAW, raw_name)).convert("RGBA")
    sub = fit(pair, W * 0.96, H * 0.92)
    sub, pad = outlined(sub, 8)
    x = (W - sub.width) // 2
    y = H - sub.height + pad + 10
    img.alpha_composite(sub, (x, y))
    sweat(img, x + sub.width * 0.33, y + sub.height * 0.17, 56, -30)
    sweat(img, x + sub.width * 0.16, y + sub.height * 0.2, 44, 35)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.08, 0.12, 40), (0.92, 0.1, 44), (0.04, 0.6, 26), (0.96, 0.62, 30)):
        sparkle(d, W * sx, H * sy, r, (*mix(GOLD, WHITE, 0.5), 255))
    vignette(img, 0.5)
    img.convert("RGB").save(os.path.join(OUT, out_name), optimize=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    icon()
    thumb_progression()
    thumb_versus("versus_PumpGod.png", "thumb_versus_pumpgod.png", (255, 170, 60), (120, 30, 10), (255, 190, 60))
    thumb_versus("versus_Santa.png", "thumb_versus_santa.png", (60, 170, 90), (10, 50, 30), (255, 80, 80), snow=True)
    print("Page : icon_godmogger.png, thumb_progression.png, thumb_versus_pumpgod.png, thumb_versus_santa.png")
