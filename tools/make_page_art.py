"""Icône et vignettes de la page du jeu (sans texte), à partir des rendus 3D de Blender.

1. blender -b assets/blender/wardrobe.blend --python tools/blender/render_page_scenes.py   (MOG_INTERP=Linear)
2. py -3 tools/make_page_art.py
(Version actuelle : v6, d'après les vignettes de musculation qui marchent, D156 ; v1 à v5 restent pour mémoire.)

Entrée : assets/export/page/raw/*.png (fond transparent). Sortie : assets/export/page/
  icon_godmogger.png (512 x 512) ; thumb_progression.png, thumb_versus_pumpgod.png, thumb_versus_santa.png (1920 x 1080).
Style de l'interface du jeu : fonds violets à rayons, contour d'encre épais (Ui.Ink), or, effets de BD.
"""

import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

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


# ------------------------------------------------------------------------------------------------ version 2
# Inspirée des vignettes qui marchent sur Roblox (muscu, tendances) : un sujet énorme qui remplit le cadre, l'accessoire
# du genre (barre géante) lisible en tout petit, un contraste avant / après, fonds clairs et saturés, contour épais.
# Rendus : tools/blender/render_page_art.py (plans icon2, transform, versus2_*), cadrés dans Blender (pas de recadrage).


def ink_outline(raw, width):
    """Contour d'encre autour du sujet seulement (l'ombre au sol, semi-transparente, n'en a pas)"""
    solid = raw.getchannel("A").point(lambda v: 255 if v > 200 else 0)
    m = solid.filter(ImageFilter.MaxFilter(width * 2 + 1)).filter(ImageFilter.GaussianBlur(1.0))
    layer = Image.new("RGBA", raw.size, (*INK, 255))
    layer.putalpha(m)
    out = Image.new("RGBA", raw.size, (0, 0, 0, 0))
    out.alpha_composite(layer)
    out.alpha_composite(raw)
    return out


def white_halo(raw, width, alpha=150):
    """Halo clair derrière le sujet, pour qu'il se détache du fond"""
    solid = raw.getchannel("A").point(lambda v: 255 if v > 200 else 0)
    m = solid.filter(ImageFilter.MaxFilter(width * 2 + 1)).filter(ImageFilter.GaussianBlur(width * 0.8))
    layer = Image.new("RGBA", raw.size, (255, 248, 225, 255))
    layer.putalpha(m.point(lambda v: v * alpha // 255))
    return layer


def shake_lines(img, cx, cy, r, count, width, side, seed=5):
    """Petits arcs de vibration à côté d'un objet lourd (côté -1 à gauche, 1 à droite)"""
    d = ImageDraw.Draw(img)
    for k in range(count):
        rr = r * (1 + 0.28 * k)
        box = [cx - rr, cy - rr, cx + rr, cy + rr]
        a0, a1 = (-35, 35) if side > 0 else (145, 215)
        d.arc(box, a0, a1, fill=(*INK, 255), width=width + 6)
        d.arc(box, a0, a1, fill=(*WHITE, 255), width=width)


def effort_marks(img, cx, cy, size):
    """Traits d'effort de BD au-dessus de la tête (trois traits qui rayonnent)"""
    d = ImageDraw.Draw(img)
    for a in (-60, -90, -120):
        r = math.radians(a)
        p0 = (cx + size * 0.55 * math.cos(r), cy + size * 0.55 * math.sin(r))
        p1 = (cx + size * math.cos(r), cy + size * math.sin(r))
        d.line([p0, p1], fill=(*INK, 255), width=int(size * 0.2))
        d.line([p0, p1], fill=(*WHITE, 255), width=int(size * 0.1))


def chevrons(img, x, y, size, count, color):
    d = ImageDraw.Draw(img)
    for k in range(count):
        cx = x + k * size * 0.75
        pts = [(cx, y - size / 2), (cx + size * 0.45, y), (cx, y + size / 2), (cx - size * 0.22, y + size / 2),
               (cx + size * 0.23, y), (cx - size * 0.22, y - size / 2)]
        d.polygon(pts, fill=(*color, 255), outline=(*INK, 255), width=max(4, int(size * 0.09)))


def icon2():
    S = 1024
    img = radial(S, S, (255, 214, 90), (130, 20, 160), center=(0.5, 0.42), reach=0.58)
    img.alpha_composite(rays(S, S, (255, 245, 200), 70, count=18, center=(0.5, 0.42), fade=0.9))
    img.alpha_composite(rays(S, S, (255, 120, 210), 60, count=18, center=(0.5, 0.42), turn=math.pi / 18, fade=0.9))
    halftone(img, (0, 1), 24, 8, (120, 20, 150), 120)
    halftone(img, (1, 1), 24, 8, (120, 20, 150), 120)
    raw = Image.open(os.path.join(RAW, "icon2_hero.png")).convert("RGBA").resize((S, S), Image.LANCZOS)
    img.alpha_composite(white_halo(raw, 14, 130))
    img.alpha_composite(ink_outline(raw, 7))
    # La barre tremble, il transpire, ça brille
    shake_lines(img, S * 0.06, S * 0.42, S * 0.2, 2, 9, -1)
    shake_lines(img, S * 0.95, S * 0.4, S * 0.24, 2, 9, 1)
    sweat(img, S * 0.36, S * 0.5, 70, 30)
    sweat(img, S * 0.64, S * 0.47, 60, -32)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.17, 0.3, 36), (0.88, 0.22, 42), (0.08, 0.55, 22), (0.92, 0.6, 26)):
        sparkle(d, S * sx, S * sy, r, (255, 255, 240, 255))
    vignette(img, 0.3)
    img.resize((512, 512), Image.LANCZOS).convert("RGB").save(os.path.join(OUT, "icon_godmogger.png"), optimize=True)


def thumb_transform():
    # Gauche : le Normie, fond gris-bleu triste ; droite : le GOD MOGGER, explosion dorée
    sad = radial(W, H, (120, 135, 170), (40, 44, 72), center=(0.2, 0.5), reach=0.6)
    win = radial(W, H, (255, 210, 80), (150, 25, 150), center=(0.68, 0.38), reach=0.55)
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(W * 0.42, 0), (W, 0), (W, H), (W * 0.34, H)], fill=255)
    img = sad.copy()
    img.paste(win, (0, 0), mask)
    r = rays(W, H, (255, 245, 200), 60, count=24, center=(0.68, 0.38), fade=0.9)
    r.putalpha(ImageChops.multiply(r.getchannel("A"), mask))
    img.alpha_composite(r)
    halftone(img, (0, 1), 30, 9, (25, 28, 50), 110)
    halftone(img, (1, 0), 30, 9, (130, 30, 150), 90)
    # Pluie sur le Normie
    rnd = random.Random(4)
    d = ImageDraw.Draw(img)
    for _ in range(70):
        x, y = rnd.uniform(0, W * 0.4), rnd.uniform(0, H)
        if x < W * 0.42 - (y / H) * W * 0.08:
            d.line([(x, y), (x - 10, y + 34)], fill=(200, 215, 240, 150), width=4)
    # Bordure de la coupe : trait d'encre et liseré doré
    d.line([(W * 0.42, 0), (W * 0.34, H)], fill=(*INK, 255), width=22)
    d.line([(W * 0.42, 0), (W * 0.34, H)], fill=(*GOLD, 255), width=8)
    raw = Image.open(os.path.join(RAW, "transform.png")).convert("RGBA").resize((W, H), Image.LANCZOS)
    img.alpha_composite(white_halo(raw, 12, 110))
    img.alpha_composite(ink_outline(raw, 6))
    chevrons(img, W * 0.37, H * 0.9, 80, 3, GOLD)
    sweat(img, W * 0.19, H * 0.44, 60, 30)
    sweat(img, W * 0.275, H * 0.45, 50, -30)
    sweat(img, W * 0.17, H * 0.56, 40, 50)
    shake_lines(img, W * 0.12, H * 0.66, H * 0.06, 2, 7, -1)
    shake_lines(img, W * 0.385, H * 0.6, H * 0.06, 2, 7, 1)
    d = ImageDraw.Draw(img)
    for sx, sy, rr in ((0.55, 0.12, 40), (0.95, 0.08, 46), (0.56, 0.6, 26), (0.97, 0.62, 30), (0.78, 0.06, 26)):
        sparkle(d, W * sx, H * sy, rr, (255, 255, 240, 255))
    vignette(img, 0.35)
    img.convert("RGB").save(os.path.join(OUT, "thumb_progression.png"), optimize=True)


def thumb_versus2(raw_name, out_name, right_inner, right_outer, accent, snow=False):
    left = radial(W, H, (255, 130, 220), (110, 20, 150), center=(0.25, 0.42), reach=0.55)
    right = radial(W, H, right_inner, right_outer, center=(0.75, 0.42), reach=0.6)
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(W * 0.56, 0), (W, 0), (W, H), (W * 0.46, H)], fill=255)
    img = left.copy()
    img.paste(right, (0, 0), mask)
    img.alpha_composite(rays(W, H, (255, 245, 210), 55, count=26, center=(0.5, 0.36), fade=0.95))
    halftone(img, (0, 1), 30, 9, (120, 20, 150), 100)
    halftone(img, (1, 1), 30, 9, tuple(c // 2 for c in right_outer), 110)
    burst(img, W * 0.5, H * 0.3, 260, 150, 12, GOLD, 10, rotate=0.1)
    burst(img, W * 0.5, H * 0.3, 165, 95, 12, mix(GOLD, WHITE, 0.6), 0, rotate=0.35)
    bolt(img, (W * 0.53, -20), (W * 0.5, H * 0.45), 30, mix(GOLD, WHITE, 0.3), INK, zig=5, seed=2)
    bolt(img, (W * 0.5, H * 0.45), (W * 0.47, H + 30), 30, mix(GOLD, WHITE, 0.3), INK, zig=5, seed=7)
    img.alpha_composite(glow(W, H, W * 0.75, H * 0.45, 380, accent, 120))
    if snow:
        rnd = random.Random(12)
        d = ImageDraw.Draw(img)
        for _ in range(120):
            x, y, rr = rnd.uniform(0, W), rnd.uniform(0, H), rnd.uniform(3, 10)
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(255, 255, 255, rnd.randint(150, 235)))
    raw = Image.open(os.path.join(RAW, raw_name)).convert("RGBA").resize((W, H), Image.LANCZOS)
    img.alpha_composite(white_halo(raw, 12, 110))
    img.alpha_composite(ink_outline(raw, 6))
    sweat(img, W * 0.24, H * 0.36, 52, 30)
    sweat(img, W * 0.4, H * 0.33, 46, -30)
    d = ImageDraw.Draw(img)
    for sx, sy, rr in ((0.06, 0.12, 40), (0.94, 0.08, 44), (0.04, 0.62, 26), (0.97, 0.66, 30)):
        sparkle(d, W * sx, H * sy, rr, (255, 255, 240, 255))
    vignette(img, 0.35)
    img.convert("RGB").save(os.path.join(OUT, out_name), optimize=True)


# ------------------------------------------------------------------------------------------------ version 3
# Vraies scènes 3D (tools/blender/render_page_scenes.py : arène du jeu la nuit, projecteurs, brume, flou) ; ici on
# ne fait que la finition « cinéma » : halo lumineux (bloom), contraste, couleurs, étincelles, vignettage.
from PIL import ImageEnhance  # noqa: E402


def bloom(img, threshold=246, radius=0.018, strength=0.55):
    w, h = img.size
    gray = img.convert("L").point(lambda v: 255 if v > threshold else int(v * (v / 255) ** 24))
    bright = Image.composite(img.convert("RGB"), Image.new("RGB", img.size, (0, 0, 0)), gray)
    glow1 = bright.filter(ImageFilter.GaussianBlur(max(w, h) * radius))
    glow2 = bright.filter(ImageFilter.GaussianBlur(max(w, h) * radius * 3))
    out = ImageChops.add(img.convert("RGB"), glow1.point(lambda v: int(v * strength)))
    return ImageChops.add(out, glow2.point(lambda v: int(v * strength * 0.6)))


def grade(img, contrast=1.1, saturation=1.22, brightness=0.97):
    img = ImageEnhance.Contrast(img).enhance(contrast)
    img = ImageEnhance.Color(img).enhance(saturation)
    return ImageEnhance.Brightness(img).enhance(brightness)


def tint(img, color, alpha, box=None, feather=0.0):
    """Voile de couleur (ombres froides ou chaudes) sur tout ou partie de l'image"""
    w, h = img.size
    layer = Image.new("RGBA", (w, h), (*color, 0))
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rectangle(box or [0, 0, w, h], fill=alpha)
    if feather:
        m = m.filter(ImageFilter.GaussianBlur(feather))
    layer.putalpha(m)
    base = img.convert("RGBA")
    blended = ImageChops.soft_light(base.convert("RGB"), Image.new("RGB", (w, h), color)).convert("RGBA")
    base.paste(blended, (0, 0), m)
    return base


def sparks(img, cx, cy, spread, count, seed, colors=((255, 220, 120), (255, 160, 60), (255, 255, 230))):
    """Étincelles et braises qui volent (traits lumineux flous)"""
    w, h = img.size
    rnd = random.Random(seed)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(count):
        a = rnd.uniform(0, 2 * math.pi)
        r = abs(rnd.gauss(0, spread))
        x, y = cx + r * math.cos(a), cy + r * math.sin(a) * 0.7
        ln = rnd.uniform(4, 22) * w / 1920
        col = rnd.choice(colors)
        d.line([(x, y), (x + ln * math.cos(a), y + ln * math.sin(a))], fill=(*col, rnd.randint(160, 255)),
               width=max(2, int(rnd.uniform(2, 5) * w / 1920)))
    glow_ = layer.filter(ImageFilter.GaussianBlur(6 * w / 1920))
    img.alpha_composite(glow_)
    img.alpha_composite(glow_)
    img.alpha_composite(layer)


def clash(img, cx, cy, r, color):
    """Choc d'énergie entre deux adversaires : cœur blanc, halo coloré, rayons fins"""
    w, h = img.size
    img.alpha_composite(glow(w, h, cx, cy, r * 2.0, color, 110))
    img.alpha_composite(glow(w, h, cx, cy, r * 0.6, (255, 250, 230), 200))
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    rnd = random.Random(9)
    for _ in range(26):
        a = rnd.uniform(0, 2 * math.pi)
        l1 = r * rnd.uniform(1.6, 3.6)
        d.line([(cx + r * 0.3 * math.cos(a), cy + r * 0.3 * math.sin(a)), (cx + l1 * math.cos(a), cy + l1 * math.sin(a))],
               fill=(255, 250, 220, 200), width=max(2, int(4 * w / 1920)))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(2)))


def finish_v3(name, size, out_name, post=None, bloom_args=None, grade_args=None, square=None):
    img = Image.open(os.path.join(RAW, "scene_" + name + ".png")).convert("RGB")
    img = bloom(img, **(bloom_args or {}))
    img = grade(img, **(grade_args or {})).convert("RGBA")
    if post:
        img = post(img) or img
    vignette(img, 0.45)
    img = img.convert("RGB").resize(size, Image.LANCZOS)
    img.save(os.path.join(OUT, out_name), optimize=True)


def post_icon(img):
    w, h = img.size
    sparks(img, w * 0.5, h * 0.35, w * 0.35, 90, 2)
    for sx, sy, r in ((0.15, 0.2, 0.03), (0.86, 0.14, 0.035), (0.92, 0.48, 0.02)):
        sparkle(ImageDraw.Draw(img), w * sx, h * sy, w * r, (255, 255, 235, 255))


def post_transform(img):
    w, h = img.size
    img = tint(img, (60, 90, 170), 150, [0, 0, int(w * 0.4), h], feather=w * 0.08)  # le Normie, dans le froid
    img = tint(img, (255, 170, 60), 50, [int(w * 0.48), 0, w, h], feather=w * 0.08)  # le GOD MOGGER, dans l'or
    sparks(img, w * 0.66, h * 0.3, w * 0.22, 120, 4)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.58, 0.1, 0.018), (0.93, 0.08, 0.022), (0.8, 0.04, 0.014)):
        sparkle(d, w * sx, h * sy, w * r, (255, 255, 235, 255))
    sweat(img, w * 0.375, h * 0.4, int(w * 0.024), -30)
    sweat(img, w * 0.29, h * 0.42, int(w * 0.02), 30)
    return img


def post_versus(color):
    def run(img):
        w, h = img.size
        clash(img, w * 0.5, h * 0.36, w * 0.025, color)
        sparks(img, w * 0.5, h * 0.36, w * 0.09, 110, 6)
        return img
    return run


# ------------------------------------------------------------------------------------------------ version 4
# Quatre images très différentes, chacune dans un vrai lieu du jeu (D154) : Colosses en plein jour (icône), garage de
# maman | Colosses au soleil (progression), village de Noël la nuit (Swole Santa), Colisée au crépuscule (Dieu du Pump).


def load(name):
    return Image.open(os.path.join(RAW, "scene_" + name + ".png")).convert("RGB")


def finish4(img, out_name, size, bloom_args=None, grade_args=None, post=None, vig=0.4):
    img = bloom(img, **(bloom_args or {}))
    img = grade(img, **(grade_args or {})).convert("RGBA")
    if post:
        img = post(img) or img
    vignette(img, vig)
    img.convert("RGB").resize(size, Image.LANCZOS).save(os.path.join(OUT, out_name), optimize=True)


def icon4():
    img = load("icon4")

    def post(im):
        w, h = im.size
        d = ImageDraw.Draw(im)
        for sx, sy, r in ((0.16, 0.16, 0.035), (0.84, 0.12, 0.04), (0.9, 0.42, 0.022), (0.1, 0.45, 0.02)):
            sparkle(d, w * sx, h * sy, w * r, (255, 255, 240, 255))
        sweat(im, w * 0.33, h * 0.42, int(w * 0.07), 30)
        sweat(im, w * 0.67, h * 0.4, int(w * 0.06), -30)
    finish4(img, "icon_godmogger.png", (512, 512), {"threshold": 250, "strength": 0.35},
            {"contrast": 1.18, "saturation": 1.35, "brightness": 0.95}, post, 0.25)


def thumb_progression4():
    """Avant | après : le garage (gauche, froid et terne) et les Colosses au soleil (droite), coupés en biais par
    une déchirure dorée qui brille, flèches vers la droite"""
    gar = load("garage")
    oly = load("olympus")
    gw, gh = gar.size
    gar = grade(gar, 1.08, 0.75, 1.12)
    gar = gar.crop((int(gw * 0.28), 0, int(gw * 0.28) + int(gw * 0.66), gh)).resize((int(W * 0.66), H), Image.LANCZOS)
    ow, oh = oly.size
    oly = bloom(oly, 250, 0.02, 0.4)
    oly = grade(oly, 1.15, 1.3, 0.98)
    oly = oly.crop((0, 0, int(ow * 0.8), oh)).resize((int(W * 0.8), H), Image.LANCZOS)
    img = Image.new("RGBA", (W, H))
    img.paste(oly, (W - oly.width, 0))
    # Déchirure en zigzag de haut en bas
    rnd = random.Random(8)
    pts = []
    steps = 14
    for k in range(steps + 1):
        y = H * k / steps
        x = W * (0.47 - 0.07 * (k / steps)) + rnd.uniform(-22, 22)
        pts.append((x, y))
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(0, 0)] + pts + [(0, H)], fill=255)
    left = Image.new("RGBA", (W, H))
    left.paste(gar, (0, 0))
    img.paste(left, (0, 0), mask)
    edge = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    de = ImageDraw.Draw(edge)
    de.line(pts, fill=(255, 210, 90, 255), width=26, joint="curve")
    img.alpha_composite(edge.filter(ImageFilter.GaussianBlur(18)))
    img.alpha_composite(edge.filter(ImageFilter.GaussianBlur(6)))
    de2 = ImageDraw.Draw(img)
    de2.line(pts, fill=(*INK, 255), width=14, joint="curve")
    de2.line(pts, fill=(255, 236, 160, 255), width=6, joint="curve")
    # Flèches dorées qui montent vers le GOD MOGGER
    chevrons(img, W * 0.42, H * 0.84, 90, 3, GOLD)
    sparks(img, W * 0.75, H * 0.35, W * 0.2, 90, 4)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.62, 0.1, 0.018), (0.95, 0.08, 0.022), (0.86, 0.04, 0.014)):
        sparkle(d, W * sx, H * sy, W * r, (255, 255, 235, 255))
    sweat(img, W * 0.3, H * 0.24, int(W * 0.026), 30)
    sweat(img, W * 0.2, H * 0.27, int(W * 0.022), -30)
    vignette(img, 0.3)
    img.convert("RGB").save(os.path.join(OUT, "thumb_progression.png"), optimize=True)


def thumb_santa4():
    def post(im):
        w, h = im.size
        sparks(im, w * 0.6, h * 0.45, w * 0.12, 40, 11, ((180, 220, 255), (255, 255, 255), (255, 220, 150)))
    finish4(load("santa4"), "thumb_versus_santa.png", (W, H), {"threshold": 248, "strength": 0.6, "radius": 0.012},
            {"contrast": 1.08, "saturation": 1.3, "brightness": 1.05}, post, 0.35)


def thumb_pumpgod4():
    def post(im):
        w, h = im.size
        sparks(im, w * 0.5, h * 0.6, w * 0.35, 140, 13)
    finish4(load("pumpgod4"), "thumb_versus_pumpgod.png", (W, H), {"threshold": 248, "strength": 0.5},
            {"contrast": 1.08, "saturation": 1.25, "brightness": 1.0}, post, 0.35)


# ------------------------------------------------------------------------------------------------ version 5
# D155 : personnages détourés grâce au masque rendu par Blender (scene_<plan>_mask*.png) : fond assombri, aura de
# flammes, éclairs, rayons et lignes de vitesse DERRIÈRE eux, contour d'encre net, puis les personnages par-dessus.


def load5(name):
    img = Image.open(os.path.join(RAW, f"scene_{name}.png")).convert("RGB")
    mask = Image.open(os.path.join(RAW, f"scene_{name}_mask.png")).split()[-1]
    boss_path = os.path.join(RAW, f"scene_{name}_mask_boss.png")
    boss = Image.open(boss_path).split()[-1] if os.path.exists(boss_path) else None
    return img, mask, boss


def grow(mask, px):
    """Masque élargi de px pixels (bords doux)"""
    m = mask.point(lambda v: 255 if v > 100 else 0)
    k = 2 * int(px) + 1
    # MaxFilter est lent sur les grands noyaux : on réduit, on dilate, on agrandit
    f = max(1, int(px // 6))
    small = m.resize((m.width // f, m.height // f), Image.BILINEAR)
    small = small.filter(ImageFilter.MaxFilter(max(3, (k // f) | 1)))
    return small.resize(m.size, Image.BILINEAR).point(lambda v: 255 if v > 90 else 0).filter(ImageFilter.GaussianBlur(1.2))


def add_light(base, layer_rgb, alpha):
    """Ajoute une lumière (mode addition) avec un masque d'intensité"""
    lit = Image.composite(layer_rgb, Image.new("RGB", base.size, (0, 0, 0)), alpha)
    return ImageChops.add(base, lit)


def background(img, subject, dark=0.72, sat=0.85, blur=0.0, tint=None):
    """Assombrit et désature le fond (hors personnages) pour que les personnages sautent aux yeux ; tint : dégradé
    (haut, bas) mêlé au fond"""
    bg = ImageEnhance.Brightness(ImageEnhance.Color(img).enhance(sat)).enhance(dark)
    if tint:
        g = Image.new("RGB", (1, 256))
        for y in range(256):
            t = y / 255
            g.putpixel((0, y), tuple(int(tint[0][i] * (1 - t) + tint[1][i] * t) for i in range(3)))
        g = g.resize(img.size, Image.BILINEAR)
        bg = ImageChops.overlay(bg, g) if len(tint) < 3 else Image.blend(bg, g, tint[2])
    if blur:
        bg = bg.filter(ImageFilter.GaussianBlur(blur))
    return Image.composite(img, bg, subject.filter(ImageFilter.GaussianBlur(6)))


def rays(size, center, color, count, seed, spread=1.0, length=1.6, width=0.035, power=1.0):
    """Rayons de lumière qui partent d'un point (derrière un personnage)"""
    w, h = size
    rnd = random.Random(seed)
    layer = Image.new("L", size, 0)
    d = ImageDraw.Draw(layer)
    cx, cy = center
    for k in range(count):
        a = (k + rnd.uniform(-0.3, 0.3)) / count * 2 * math.pi * spread - math.pi / 2 * (spread < 1)
        wa = width * rnd.uniform(0.5, 1.4)
        L = max(w, h) * length
        p1 = (cx + math.cos(a - wa) * L, cy + math.sin(a - wa) * L)
        p2 = (cx + math.cos(a + wa) * L, cy + math.sin(a + wa) * L)
        d.polygon([(cx, cy), p1, p2], fill=int(rnd.uniform(90, 200)))
    layer = layer.filter(ImageFilter.GaussianBlur(max(w, h) * 0.006))
    # Plus fort près du centre
    fall = Image.new("L", size, 0)
    fd = ImageDraw.Draw(fall)
    R = max(w, h) * 0.9
    for r in range(int(R), 0, -int(R / 40)):
        fd.ellipse((cx - r, cy - r, cx + r, cy + r), fill=int(255 * min(1.0, power * (1 - r / R) ** 1.3)))
    return Image.new("RGB", size, color), ImageChops.multiply(layer, fall)


def focus_lines(size, center, inner, count, seed, alpha=150):
    """Lignes de vitesse de manga qui convergent vers le sujet (sur le bord de l'image)"""
    w, h = size
    rnd = random.Random(seed)
    layer = Image.new("L", size, 0)
    d = ImageDraw.Draw(layer)
    cx, cy = center
    R = math.hypot(w, h)
    for _ in range(count):
        a = rnd.uniform(0, 2 * math.pi)
        r0 = inner * rnd.uniform(1.0, 1.5)
        wa = rnd.uniform(0.002, 0.008)
        p0 = (cx + math.cos(a) * r0, cy + math.sin(a) * r0)
        d.polygon([p0, (cx + math.cos(a - wa) * R, cy + math.sin(a - wa) * R),
                   (cx + math.cos(a + wa) * R, cy + math.sin(a + wa) * R)], fill=alpha)
    return layer.filter(ImageFilter.GaussianBlur(1.0))


def aura(mask, size_px, seed, rise=1.0):
    """Aura de flammes (façon super-pouvoir) : le contour du personnage étiré vers le haut en langues de feu"""
    w, h = mask.size
    rnd = random.Random(seed)
    m = mask.point(lambda v: 255 if v > 100 else 0)
    acc = Image.new("L", (w, h), 0)
    steps = 10
    for k in range(steps):
        dy = int(size_px * rise * 2.2 * k / steps)
        shifted = ImageChops.offset(m, 0, -dy)
        if dy:
            ImageDraw.Draw(shifted).rectangle((0, h - dy, w, h), fill=0)
        acc = ImageChops.lighter(acc, shifted.point(lambda v, k=k: int(v * (1 - k / steps) ** 0.7)))
    halo = acc.filter(ImageFilter.GaussianBlur(size_px * 0.55))
    # Langues : bruit étiré en hauteur
    nw, nh = max(8, w // int(size_px * 0.9)), max(4, h // int(size_px * 4))
    noise = Image.new("L", (nw, nh))
    noise.putdata([int(rnd.uniform(0, 255)) for _ in range(nw * nh)])
    noise = noise.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(size_px * 0.15))
    noise = noise.point(lambda v: max(0, min(255, int((v - 70) * 2.0))))
    tongues = ImageChops.multiply(halo.point(lambda v: min(255, v * 2)), noise)
    a = ImageChops.lighter(tongues, halo.point(lambda v: int(v * 0.55)))
    return a


def apply_aura(img, mask, size_px, seed, outer, inner, strength=1.0):
    a = aura(mask, size_px, seed)
    a = a.point(lambda v: min(255, int(v * strength)))
    img = add_light(img, Image.new("RGB", img.size, outer), a)
    core = a.point(lambda v: max(0, min(255, int((v - 120) * 2.2))))
    return add_light(img, Image.new("RGB", img.size, inner), core)


def bolt(size, p0, p1, seed, jag=0.18, depth=6, branches=3):
    """Éclair : déplacement du point milieu, avec branches ; renvoie la liste des segments"""
    rnd = random.Random(seed)

    def split(a, b, d):
        if d == 0:
            return [a, b]
        mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        nx, ny = -(b[1] - a[1]) / (L or 1), (b[0] - a[0]) / (L or 1)
        off = rnd.uniform(-jag, jag) * L
        m = (mx + nx * off, my + ny * off)
        return split(a, m, d - 1)[:-1] + split(m, b, d - 1)

    main = split(p0, p1, depth)
    paths = [main]
    for _ in range(branches):
        i = rnd.randrange(len(main) // 4, len(main) * 3 // 4)
        a = main[i]
        L = math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * rnd.uniform(0.2, 0.4)
        ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0]) + rnd.uniform(-1.0, 1.0)
        paths.append(split(a, (a[0] + math.cos(ang) * L, a[1] + math.sin(ang) * L), depth - 2))
    return paths


def draw_bolts(img, paths, color, width):
    glow = Image.new("L", img.size, 0)
    core = Image.new("L", img.size, 0)
    dg, dc = ImageDraw.Draw(glow), ImageDraw.Draw(core)
    for k, pts in enumerate(paths):
        f = 1.0 if k == 0 else 0.55
        dg.line(pts, fill=255, width=int(width * 3 * f), joint="curve")
        dc.line(pts, fill=255, width=max(2, int(width * f)), joint="curve")
    img = add_light(img, Image.new("RGB", img.size, color), glow.filter(ImageFilter.GaussianBlur(width * 4)))
    img = add_light(img, Image.new("RGB", img.size, color), glow.filter(ImageFilter.GaussianBlur(width * 1.2)))
    return add_light(img, Image.new("RGB", img.size, (255, 255, 255)), core.filter(ImageFilter.GaussianBlur(0.8)))


def cutout(img, original, mask, ink_px, ink=INK, rim=None, rim_px=0):
    """Contour d'encre net (et liseré lumineux) puis les personnages, nets, par-dessus les effets (la lueur des
    effets est faite ici, avant de poser les personnages : elle ne déborde pas sur eux)"""
    img = bloom(img, 240, 0.016, 0.5)
    if rim:
        big = grow(mask, ink_px + rim_px)
        img = add_light(img, Image.new("RGB", img.size, rim), big.filter(ImageFilter.GaussianBlur(rim_px * 1.5)))
        img.paste(Image.new("RGB", img.size, rim), mask=big)
    img.paste(Image.new("RGB", img.size, ink), mask=grow(mask, ink_px))
    m = mask.point(lambda v: 255 if v > 128 else int(v * 1.6) if v > 30 else 0)
    img.paste(original, mask=m)
    return img


def finish5(img, out_name, size, vig=0.35, contrast=1.08, sat=1.18, bright=1.0, glow=(253, 0.15)):
    img = bloom(img, glow[0], 0.016, glow[1])
    img = grade(img, contrast, sat, bright).convert("RGBA")
    vignette(img, vig)
    img = img.convert("RGB")
    if img.size != size:
        img = img.resize(size, Image.LANCZOS)
    img.save(os.path.join(OUT, out_name), optimize=True)
    return img


def icon5():
    src, mask, _ = load5("icon5")
    w, h = src.size
    img = background(src, mask, 0.97, 0.95, tint=((60, 130, 255), (255, 190, 90), 0.12))
    c = (w * 0.5, h * 0.36)
    img = add_light(img, *rays(src.size, c, (255, 210, 120), 22, 3, power=0.3))
    img = apply_aura(img, mask, w * 0.025, 7, (255, 150, 30), (255, 245, 190), 0.55)
    img = cutout(img, src, mask, w * 0.011, rim=(255, 240, 190), rim_px=w * 0.006)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.13, 0.17, 0.04), (0.87, 0.14, 0.045), (0.9, 0.5, 0.025), (0.09, 0.52, 0.022)):
        sparkle(d, w * sx, h * sy, w * r, (255, 255, 235, 255))
    finish5(img, "icon_godmogger.png", (512, 512), 0.2, 1.1, 1.25)


def thumb_progression5():
    gar, gmask, _ = load5("garage5")
    oly, omask, _ = load5("olympus5")
    W_, H_ = W, H
    # Gauche : garage terne et froid, le Normie détouré en fin contour
    g = background(gar, gmask, 1.0, 0.85)
    g = cutout(g, ImageEnhance.Color(gar).enhance(0.8), gmask, gar.width * 0.006)
    g = grade(g, 1.05, 0.7, 1.05)
    g = Image.blend(g, Image.new("RGB", g.size, (60, 80, 130)), 0.08)
    gw, gh = g.size
    # Le Normie entier (barre comprise) centré dans la partie gauche visible (avant la déchirure)
    nb = gmask.point(lambda v: 255 if v > 100 else 0).getbbox() or (0, 0, gw, gh)
    cw = int(gw * 0.78)
    x0 = max(0, min(gw - cw, int((nb[0] + nb[2]) / 2 - cw * 0.24 / 0.6)))
    g = g.crop((x0, 0, x0 + cw, gh)).resize((int(W_ * 0.6), H_), Image.LANCZOS)
    g = g.convert("RGBA")
    for sx, sy, ang in ((0.52, 0.18, 30), (0.24, 0.22, -30), (0.55, 0.32, 20)):
        sweat(g, g.width * sx, H_ * sy, int(W_ * 0.024), ang)
    # Droite : soleil, aura dorée, rayons
    ow, oh = oly.size
    o = background(oly, omask, 0.97, 0.95, tint=((60, 130, 255), (255, 190, 90), 0.12))
    o = add_light(o, *rays(oly.size, (ow * 0.5, oh * 0.3), (255, 210, 120), 26, 5, power=0.3))
    o = apply_aura(o, omask, ow * 0.02, 11, (255, 150, 30), (255, 245, 190), 0.55)
    o = cutout(o, oly, omask, ow * 0.007, rim=(255, 240, 190), rim_px=ow * 0.004)
    o = o.crop((int(ow * 0.14), 0, int(ow * 0.86), oh)).resize((int(W_ * 0.72), H_), Image.LANCZOS)
    img = Image.new("RGB", (W_, H_))
    img.paste(o, (W_ - o.width, 0))
    rnd = random.Random(8)
    pts = []
    for k in range(15):
        y = H_ * k / 14
        pts.append((W_ * (0.5 - 0.08 * (k / 14)) + rnd.uniform(-24, 24), y))
    m = Image.new("L", (W_, H_), 0)
    ImageDraw.Draw(m).polygon([(0, 0)] + pts + [(0, H_)], fill=255)
    left = Image.new("RGB", (W_, H_))
    left.paste(g.convert("RGB"), (0, 0))
    img.paste(left, (0, 0), m)
    edge = Image.new("L", (W_, H_), 0)
    ImageDraw.Draw(edge).line(pts, fill=255, width=30, joint="curve")
    img = add_light(img, Image.new("RGB", (W_, H_), (255, 190, 60)), edge.filter(ImageFilter.GaussianBlur(22)))
    d = ImageDraw.Draw(img)
    d.line(pts, fill=INK, width=16, joint="curve")
    d.line(pts, fill=(255, 238, 170), width=7, joint="curve")
    img = img.convert("RGBA")
    chevrons(img, W_ * 0.4, H_ * 0.86, 92, 3, GOLD)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.6, 0.1, 0.02), (0.95, 0.1, 0.024), (0.84, 0.05, 0.015)):
        sparkle(d, W_ * sx, H_ * sy, W_ * r, (255, 255, 235, 255))
    finish5(img.convert("RGB"), "thumb_progression.png", (W_, H_), 0.2, 1.06, 1.12)


def thumb_santa5():
    src, mask, boss = load5("santa5")
    w, h = src.size
    hero = ImageChops.subtract(mask.point(lambda v: 255 if v > 100 else 0), boss.point(lambda v: 255 if v > 100 else 0))
    img = background(src, mask, 1.05, 1.0)
    fl = focus_lines(src.size, (w * 0.5, h * 0.45), w * 0.38, 150, 4, 110)
    img = add_light(img, Image.new("RGB", src.size, (200, 225, 255)), fl)
    img = apply_aura(img, boss, w * 0.02, 5, (255, 40, 40), (255, 220, 200), 0.6)
    img = apply_aura(img, hero, w * 0.02, 9, (40, 220, 255), (230, 255, 255), 0.6)
    for k, (a, b) in enumerate((((w * 0.42, h * 0.08), (w * 0.52, h * 0.62)), ((w * 0.5, h * 0.02), (w * 0.47, h * 0.5)))):
        img = draw_bolts(img, bolt(src.size, a, b, 20 + k, branches=4), (120, 200, 255) if k else (255, 90, 80), w * 0.003)
    img = cutout(img, src, mask, w * 0.006, rim=(255, 255, 255), rim_px=w * 0.002)
    img = img.convert("RGBA")
    sparks(img, w * 0.5, h * 0.4, w * 0.12, 30, 11, ((180, 220, 255), (255, 255, 255), (255, 200, 180)))
    finish5(img.convert("RGB"), "thumb_versus_santa.png", (W, H), 0.22, 1.08, 1.2, 1.05)


def thumb_pumpgod5():
    src, mask, boss = load5("pumpgod5")
    w, h = src.size
    hero = ImageChops.subtract(mask.point(lambda v: 255 if v > 100 else 0), boss.point(lambda v: 255 if v > 100 else 0))
    img = background(src, mask, 1.0, 1.0)
    bb = boss.getbbox() or (0, 0, w, h)
    c = ((bb[0] + bb[2]) / 2, bb[1] + (bb[3] - bb[1]) * 0.2)
    img = add_light(img, *rays(src.size, c, (255, 200, 110), 30, 7, length=1.3, power=0.4))
    img = apply_aura(img, boss, w * 0.022, 3, (200, 60, 255), (255, 210, 255), 0.6)
    img = apply_aura(img, hero, w * 0.022, 13, (255, 130, 20), (255, 245, 190), 0.6)
    img = cutout(img, src, mask, w * 0.006, rim=(255, 230, 180), rim_px=w * 0.002)
    img = img.convert("RGBA")
    sparks(img, w * 0.45, h * 0.6, w * 0.35, 50, 13)
    finish5(img.convert("RGB"), "thumb_versus_pumpgod.png", (W, H), 0.22, 1.06, 1.15)


# ------------------------------------------------------------------------------------------------ version 6
# D156 : d'après les vignettes de musculation qui marchent sur Roblox : un seul message par image, fonds clairs,
# personnages énormes et nets ; effets plus sobres (liseré coloré, quelques rayons, étincelles).


def split_masks(mask, boss):
    m = mask.point(lambda v: 255 if v > 100 else 0)
    if boss is None:
        return m, None
    b = boss.point(lambda v: 255 if v > 100 else 0)
    return ImageChops.subtract(m, b), b


def glow_edge(img, mask, color, px, strength=1.0):
    """Liseré de lumière colorée autour d'un personnage (derrière lui)"""
    big = grow(mask, px)
    a = big.filter(ImageFilter.GaussianBlur(px * 1.2)).point(lambda v: min(255, int(v * strength)))
    return add_light(img, Image.new("RGB", img.size, color), a)


def icon6():
    src, mask, _ = load5("icon6")
    w, h = src.size
    img = background(src, mask, 0.85, 0.9, tint=((40, 120, 255), (255, 190, 80)))
    img = add_light(img, *rays(src.size, (w * 0.5, h * 0.45), (255, 215, 120), 20, 3, power=0.4))
    img = apply_aura(img, mask, w * 0.03, 7, (255, 150, 30), (255, 245, 190), 0.55)
    img = cutout(img, src, mask, w * 0.009, rim=(255, 255, 255), rim_px=w * 0.006)
    img = img.convert("RGBA")
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.12, 0.15, 0.045), (0.88, 0.13, 0.05), (0.92, 0.52, 0.028), (0.08, 0.55, 0.025)):
        sparkle(d, w * sx, h * sy, w * r, (255, 255, 235, 255))
    sweat(img, w * 0.24, h * 0.26, int(w * 0.04), 30)
    sweat(img, w * 0.78, h * 0.24, int(w * 0.035), -30)
    finish5(img.convert("RGB"), "icon_godmogger.png", (512, 512), 0.25, 1.08, 1.2)


def thumb_progression6():
    """Jour 1 | jour 200 sans texte : la même double biceps, Normie dans le garage (froid) et GOD MOGGER devant les
    Colosses (soleil), coupés en biais par un éclair doré ; flèches qui vont vers la droite"""
    bef, bmask, _ = load5("before6")
    aft, amask, _ = load5("after6")
    b = background(bef, bmask, 0.65, 0.6, tint=((40, 60, 120), (20, 30, 70)))
    b = cutout(b, bef, bmask, bef.width * 0.007, rim=(170, 200, 255), rim_px=bef.width * 0.003)
    b = Image.blend(b, Image.new("RGB", b.size, (70, 100, 170)), 0.12)
    a = background(aft, amask, 0.85, 0.95, tint=((40, 120, 255), (255, 190, 80)))
    a = add_light(a, *rays(aft.size, (aft.width * 0.5, aft.height * 0.4), (255, 215, 120), 24, 5, power=0.5))
    a = apply_aura(a, amask, aft.width * 0.03, 11, (255, 150, 30), (255, 245, 190), 0.6)
    a = cutout(a, aft, amask, aft.width * 0.007, rim=(255, 255, 255), rim_px=aft.width * 0.004)
    bw, bh = b.size
    b = b.crop((int(bw * 0.2), 0, int(bw * 0.8), bh)).resize((int(W * 0.56), H), Image.LANCZOS)
    aw, ah = a.size
    a = a.crop((int(aw * 0.12), 0, int(aw * 0.88), ah)).resize((int(W * 0.7), H), Image.LANCZOS)
    img = Image.new("RGB", (W, H))
    img.paste(a, (W - a.width, 0))
    rnd = random.Random(8)
    pts = []
    for k in range(15):
        pts.append((W * (0.5 - 0.06 * (k / 14)) + rnd.uniform(-18, 18), H * k / 14))
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).polygon([(0, 0)] + pts + [(0, H)], fill=255)
    left = Image.new("RGB", (W, H))
    left.paste(b, (0, 0))
    img.paste(left, (0, 0), m)
    edge = Image.new("L", (W, H), 0)
    ImageDraw.Draw(edge).line(pts, fill=255, width=26, joint="curve")
    img = add_light(img, Image.new("RGB", (W, H), (255, 190, 60)), edge.filter(ImageFilter.GaussianBlur(20)))
    d = ImageDraw.Draw(img)
    d.line(pts, fill=INK, width=16, joint="curve")
    d.line(pts, fill=(255, 240, 175), width=7, joint="curve")
    img = img.convert("RGBA")
    for sx, sy, ang in ((0.2, 0.2, 30), (0.38, 0.24, -30), (0.33, 0.12, 15)):
        sweat(img, W * sx, H * sy, int(W * 0.02), ang)
    chevrons(img, W * 0.41, H * 0.84, 92, 3, GOLD)
    d = ImageDraw.Draw(img)
    for sx, sy, r in ((0.58, 0.12, 0.02), (0.95, 0.1, 0.024), (0.9, 0.55, 0.016), (0.55, 0.6, 0.014)):
        sparkle(d, W * sx, H * sy, W * r, (255, 255, 235, 255))
    finish5(img.convert("RGB"), "thumb_progression.png", (W, H), 0.28, 1.06, 1.12)


def flash(img, center, r, color):
    """Éclat lumineux doux (choc entre deux poings) : halo coloré et cœur blanc, en mode addition"""
    a = Image.new("L", img.size, 0)
    d = ImageDraw.Draw(a)
    cx, cy = center
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    img = add_light(img, Image.new("RGB", img.size, color), a.filter(ImageFilter.GaussianBlur(r * 0.8)))
    core = Image.new("L", img.size, 0)
    ImageDraw.Draw(core).ellipse((cx - r * 0.35, cy - r * 0.35, cx + r * 0.35, cy + r * 0.35), fill=255)
    return add_light(img, Image.new("RGB", img.size, (255, 255, 255)), core.filter(ImageFilter.GaussianBlur(r * 0.2)))


def thumb_santa6():
    src, mask, boss = load5("santa6")
    w, h = src.size
    hero, b = split_masks(mask, boss)
    img = background(src, mask, 0.9, 1.0, tint=((50, 130, 255), (230, 240, 255)))
    fl = focus_lines(src.size, (w * 0.5, h * 0.45), w * 0.42, 120, 4, 120)
    img = add_light(img, Image.new("RGB", src.size, (255, 255, 255)), fl)
    img = glow_edge(img, b, (255, 60, 60), w * 0.012, 1.2)
    img = glow_edge(img, hero, (60, 200, 255), w * 0.012, 1.2)
    img = cutout(img, src, mask, w * 0.006, rim=(255, 255, 255), rim_px=w * 0.003)
    img = img.convert("RGBA")
    img = flash(img.convert("RGB"), (w * 0.46, h * 0.33), w * 0.07, (150, 225, 255)).convert("RGBA")
    sparks(img, w * 0.46, h * 0.33, w * 0.08, 40, 11, ((255, 255, 255), (180, 230, 255), (255, 200, 180)))
    finish5(img.convert("RGB"), "thumb_versus_santa.png", (W, H), 0.3, 1.08, 1.15)


def thumb_pumpgod6():
    src, mask, boss = load5("pumpgod6")
    w, h = src.size
    hero, b = split_masks(mask, boss)
    img = background(src, mask, 0.8, 1.0)
    bb = boss.getbbox() or (0, 0, w, h)
    c = ((bb[0] + bb[2]) / 2, bb[1] + (bb[3] - bb[1]) * 0.18)
    img = add_light(img, *rays(src.size, c, (255, 200, 100), 28, 7, length=1.3, power=0.6))
    img = apply_aura(img, b, w * 0.03, 3, (190, 70, 255), (255, 215, 255), 0.7)
    img = glow_edge(img, hero, (255, 160, 40), w * 0.012, 1.2)
    img = cutout(img, src, mask, w * 0.006, rim=(255, 240, 200), rim_px=w * 0.003)
    img = img.convert("RGBA")
    sparks(img, w * 0.45, h * 0.6, w * 0.35, 80, 13)
    finish5(img.convert("RGB"), "thumb_versus_pumpgod.png", (W, H), 0.32, 1.06, 1.12)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    icon5()
    thumb_progression5()
    thumb_santa5()
    thumb_pumpgod5()
    print("Page : icon_godmogger.png, thumb_progression.png, thumb_versus_pumpgod.png, thumb_versus_santa.png")
