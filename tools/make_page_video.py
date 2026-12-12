# Vidéo de la page du jeu (D159) : finition 2D de chaque image rendue par tools/blender/render_page_video.py, avec les
# effets des vignettes v7 (make_page_art.py) animés : contour d'encre, auras de flammes qui montent, rayons qui
# tournent, éclairs, étincelles, gouttes de sueur ; puis enchaînement des plans par des flashs et montage ffmpeg.
# Aucun texte dans l'image (règles du projet). Sortie : assets/export/page/video_godmogger.mp4 (1920 x 1080, 30 s max).
#
#   py -3 tools/make_page_video.py
import math
import os
import random
import subprocess
import sys
from multiprocessing import Pool

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_page_art as art  # noqa: E402

VIDEO = os.path.join(art.RAW, "video")
FRAMES_OUT = os.path.join(VIDEO, "out")
FINAL = os.path.join(art.OUT, "video_godmogger.mp4")
FPS = int(os.environ.get("MOG_FPS", "24"))
SHOTS = ["garage5", "olympus5", "santa5", "pumpgod5", "icon5"]
FLASH_IN, FLASH_OUT = 6, 4  # images de flash blanc au début / à la fin de chaque plan


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------------------------- effets animés
def rays_turning(size, center, color, count, seed, turn, length=1.6, width=0.035, power=1.0):
    """Rayons de lumière qui tournent lentement (turn en radians)"""
    w, h = size
    rnd = random.Random(seed)
    layer = Image.new("L", size, 0)
    d = ImageDraw.Draw(layer)
    cx, cy = center
    for k in range(count):
        a = (k + rnd.uniform(-0.3, 0.3)) / count * 2 * math.pi + turn
        wa = width * rnd.uniform(0.5, 1.4)
        L = max(w, h) * length
        d.polygon([(cx, cy), (cx + math.cos(a - wa) * L, cy + math.sin(a - wa) * L),
                   (cx + math.cos(a + wa) * L, cy + math.sin(a + wa) * L)], fill=int(rnd.uniform(90, 200)))
    layer = layer.filter(ImageFilter.GaussianBlur(max(w, h) * 0.006))
    fall = Image.new("L", size, 0)
    fd = ImageDraw.Draw(fall)
    R = max(w, h) * 0.9
    for r in range(int(R), 0, -int(R / 40)):
        fd.ellipse((cx - r, cy - r, cx + r, cy + r), fill=int(255 * min(1.0, power * (1 - r / R) ** 1.3)))
    return Image.new("RGB", size, color), ImageChops.multiply(layer, fall)


_noise_cache = {}


def flame_noise(size, size_px, seed):
    """Bruit étiré en hauteur, deux fois plus haut que l'image : on le fait défiler vers le haut (flammes qui montent)"""
    key = (size, int(size_px), seed)
    if key not in _noise_cache:
        w, h = size
        rnd = random.Random(seed)
        nw, nh = max(8, w // int(size_px * 0.9)), max(4, 2 * h // int(size_px * 4))
        n = Image.new("L", (nw, nh))
        n.putdata([int(rnd.uniform(0, 255)) for _ in range(nw * nh)])
        n = n.resize((w, 2 * h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(size_px * 0.15))
        _noise_cache[key] = n.point(lambda v: max(0, min(255, int((v - 70) * 2.0))))
    return _noise_cache[key]


def aura_rising(mask, size_px, seed, t, speed=0.35):
    """Aura de flammes (comme make_page_art.aura) dont les langues montent avec le temps t (secondes)"""
    w, h = mask.size
    m = mask.point(lambda v: 255 if v > 100 else 0)
    acc = Image.new("L", (w, h), 0)
    steps = 8
    for k in range(steps):
        dy = int(size_px * 2.2 * k / steps)
        shifted = ImageChops.offset(m, 0, -dy)
        if dy:
            ImageDraw.Draw(shifted).rectangle((0, h - dy, w, h), fill=0)
        acc = ImageChops.lighter(acc, shifted.point(lambda v, k=k: int(v * (1 - k / steps) ** 0.7)))
    halo = acc.filter(ImageFilter.GaussianBlur(size_px * 0.55))
    noise = flame_noise((w, h), size_px, seed)
    off = int((t * speed * h) % h)
    band = noise.crop((0, h - off, w, 2 * h - off))
    tongues = ImageChops.multiply(halo.point(lambda v: min(255, v * 2)), band)
    return ImageChops.lighter(tongues, halo.point(lambda v: int(v * 0.55)))


def apply_aura_rising(img, mask, size_px, seed, t, outer, inner, strength):
    a = aura_rising(mask, size_px, seed, t).point(lambda v: min(255, int(v * strength)))
    img = art.add_light(img, Image.new("RGB", img.size, outer), a)
    core = a.point(lambda v: max(0, min(255, int((v - 120) * 2.2))))
    return art.add_light(img, Image.new("RGB", img.size, inner), core)


def embers(img, t, seed, area, count, rise, colors=((255, 220, 120), (255, 160, 60), (255, 255, 230))):
    """Braises qui montent (positions calculées à partir du temps : rien ne saute d'une image à l'autre)"""
    w, h = img.size
    rnd = random.Random(seed)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = area
    for _ in range(count):
        px, py = rnd.uniform(x0, x1), rnd.uniform(y0, y1)
        v = rise * rnd.uniform(0.6, 1.4)
        phase = rnd.uniform(0, 1)
        life = ((t * v / (y1 - y0)) + phase) % 1.0
        y = y1 - life * (y1 - y0)
        x = px + math.sin(t * 2 + phase * 9) * w * 0.01
        ln = rnd.uniform(4, 14) * w / 1920
        col = rnd.choice(colors)
        alpha = int(255 * math.sin(life * math.pi))
        d.line([(x, y), (x + ln * 0.3, y + ln)], fill=(*col, alpha), width=max(2, int(3 * w / 1920)))
    g = layer.filter(ImageFilter.GaussianBlur(5 * w / 1920))
    img.alpha_composite(g)
    img.alpha_composite(layer)


def twinkles(img, t, spots, color=(255, 255, 235)):
    d = ImageDraw.Draw(img)
    w, h = img.size
    for k, (sx, sy, r) in enumerate(spots):
        s = 0.55 + 0.45 * math.sin(t * 3.2 + k * 1.9)
        art.sparkle(d, w * sx, h * sy, w * r * s, (*color, 255))


def sweat_drops(img, t, head, size):
    """Gouttes de sueur qui jaillissent de la tête et tombent, l'une après l'autre"""
    hx, hy = head
    for k, (dx, ang) in enumerate(((-1.0, -30), (1.0, 30), (-0.6, -20), (0.7, 25))):
        life = (t * 0.9 + k * 0.27) % 1.0
        x = hx + dx * size * (2.4 + life * 2.0)
        y = hy - size * 0.6 + size * (-1.2 * life + 5.0 * life * life)
        if life < 0.85:
            art.sweat(img, x, y, int(size * (0.8 + 0.2 * math.sin(k))), ang)


def white_flash(img, amount):
    if amount <= 0:
        return img
    return Image.blend(img, Image.new("RGB", img.size, (255, 252, 240)), min(1.0, amount))


def zoom(img, k):
    if k <= 1.0:
        return img
    w, h = img.size
    cw, ch = int(w / k), int(h / k)
    x, y = (w - cw) // 2, (h - ch) // 2
    return img.crop((x, y, x + cw, y + ch)).resize((w, h), Image.LANCZOS)


def finish_frame(img, contrast=1.06, sat=1.12, vig=0.2):
    img = art.bloom(img, 253, 0.016, 0.15)
    img = art.grade(img, contrast, sat, 1.0).convert("RGBA")
    art.vignette(img, vig)
    return img.convert("RGB")


# ------------------------------------------------------------------------------------------------- plans
def head_of(mask):
    bb = mask.point(lambda v: 255 if v > 100 else 0).getbbox()
    if not bb:
        return (mask.width / 2, mask.height / 3)
    return ((bb[0] + bb[2]) / 2, bb[1] + (bb[3] - bb[1]) * 0.12)


def garage(src, mask, boss, t, w, h):
    img = art.background(src, mask, 1.0, 0.85)
    img = art.cutout(img, ImageEnhance.Color(src).enhance(0.85), mask, w * 0.005)
    img = Image.blend(img, Image.new("RGB", img.size, (60, 80, 130)), 0.08).convert("RGBA")
    hx, hy = head_of(mask)
    sweat_drops(img, t, (hx, hy), w * 0.024)
    return finish_frame(img.convert("RGB"), 1.05, 0.9)


def olympus(src, mask, boss, t, w, h):
    img = art.background(src, mask, 0.97, 0.95, tint=((60, 130, 255), (255, 190, 90), 0.12))
    img = art.add_light(img, *rays_turning(src.size, (w * 0.5, h * 0.3), (255, 210, 120), 26, 5, t * 0.12, power=0.3))
    img = apply_aura_rising(img, mask, w * 0.02, 11, t, (255, 150, 30), (255, 245, 190), 0.55)
    img = art.cutout(img, src, mask, w * 0.006, rim=(255, 240, 190), rim_px=w * 0.003)
    img = img.convert("RGBA")
    twinkles(img, t, ((0.1, 0.12, 0.018), (0.9, 0.1, 0.02), (0.78, 0.06, 0.012)))
    return finish_frame(img.convert("RGB"))


def santa(src, mask, boss, t, w, h):
    hero = ImageChops.subtract(mask.point(lambda v: 255 if v > 100 else 0), boss.point(lambda v: 255 if v > 100 else 0))
    img = art.background(src, mask, 1.05, 1.0)
    fl = art.focus_lines(src.size, (w * 0.5, h * 0.45), w * 0.38, 150, 4 + int(t * 8) % 3, 90)
    img = art.add_light(img, Image.new("RGB", src.size, (200, 225, 255)), fl)
    img = apply_aura_rising(img, boss, w * 0.02, 5, t, (255, 40, 40), (255, 220, 200), 0.6)
    img = apply_aura_rising(img, hero, w * 0.02, 9, t, (40, 220, 255), (230, 255, 255), 0.6)
    # Éclairs entre les deux : ils changent de forme 8 fois par seconde et clignotent
    k = int(t * 8)
    if k % 4 != 3:
        for j, (a, b) in enumerate((((w * 0.42, h * 0.08), (w * 0.52, h * 0.62)), ((w * 0.5, h * 0.02), (w * 0.47, h * 0.5)))):
            img = art.draw_bolts(img, art.bolt(src.size, a, b, 20 + j + 7 * k, branches=4),
                                 (120, 200, 255) if j else (255, 90, 80), w * 0.003)
    img = art.cutout(img, src, mask, w * 0.006, rim=(255, 255, 255), rim_px=w * 0.002)
    img = img.convert("RGBA")
    art.sparks(img, w * 0.5, h * 0.4, w * 0.12, 24, 11 + int(t * 12),
               ((180, 220, 255), (255, 255, 255), (255, 200, 180)))
    return finish_frame(img.convert("RGB"), 1.08, 1.2, 0.22)


def pumpgod(src, mask, boss, t, w, h):
    hero = ImageChops.subtract(mask.point(lambda v: 255 if v > 100 else 0), boss.point(lambda v: 255 if v > 100 else 0))
    img = art.background(src, mask, 1.0, 1.0)
    bb = boss.point(lambda v: 255 if v > 100 else 0).getbbox() or (0, 0, w, h)
    c = ((bb[0] + bb[2]) / 2, bb[1] + (bb[3] - bb[1]) * 0.2)
    img = art.add_light(img, *rays_turning(src.size, c, (255, 200, 110), 30, 7, -t * 0.1, length=1.3, power=0.4))
    img = apply_aura_rising(img, boss, w * 0.022, 3, t, (200, 60, 255), (255, 210, 255), 0.6)
    img = apply_aura_rising(img, hero, w * 0.022, 13, t, (255, 130, 20), (255, 245, 190), 0.6)
    img = art.cutout(img, src, mask, w * 0.006, rim=(255, 230, 180), rim_px=w * 0.002)
    img = img.convert("RGBA")
    embers(img, t, 13, (0, h * 0.2, w, h), 70, h * 0.25)
    return finish_frame(img.convert("RGB"), 1.06, 1.15, 0.22)


def icon(src, mask, boss, t, w, h):
    img = art.background(src, mask, 0.97, 0.95, tint=((60, 130, 255), (255, 190, 90), 0.12))
    img = art.add_light(img, *rays_turning(src.size, (w * 0.5, h * 0.36), (255, 210, 120), 22, 3, t * 0.15, power=0.32))
    img = apply_aura_rising(img, mask, w * 0.016, 7, t, (255, 150, 30), (255, 245, 190), 0.6)
    img = art.cutout(img, src, mask, w * 0.006, rim=(255, 240, 190), rim_px=w * 0.0035)
    img = img.convert("RGBA")
    twinkles(img, t, ((0.2, 0.17, 0.022), (0.8, 0.14, 0.025), (0.86, 0.5, 0.014), (0.14, 0.52, 0.012)))
    return finish_frame(img.convert("RGB"), 1.08, 1.15, 0.2)


LOOKS = {"garage5": garage, "olympus5": olympus, "santa5": santa, "pumpgod5": pumpgod, "icon5": icon}


def frame_job(job):
    shot, i, n, index = job
    folder = os.path.join(VIDEO, shot)
    num = f"{i:04d}"
    src = Image.open(os.path.join(folder, f"f_{num}.png")).convert("RGB")
    mask = Image.open(os.path.join(folder, f"m_{num}.png")).split()[-1]
    bpath = os.path.join(folder, f"b_{num}.png")
    boss = Image.open(bpath).split()[-1] if os.path.exists(bpath) else None
    w, h = src.size
    t = (i - 1) / FPS
    img = LOOKS[shot](src, mask, boss, t, w, h)
    # Enchaînements : flash blanc à l'entrée et à la sortie ; le premier plan s'ouvre sans flash, le dernier finit net
    first, last = shot == SHOTS[0], shot == SHOTS[-1]
    if not first and i <= FLASH_IN:
        img = white_flash(img, 1 - ease((i - 1) / FLASH_IN))
        img = zoom(img, 1 + 0.06 * (1 - (i - 1) / FLASH_IN))
    if not last and i > n - FLASH_OUT:
        k = (i - (n - FLASH_OUT)) / FLASH_OUT
        img = zoom(img, 1 + 0.1 * ease(k))
        img = white_flash(img, ease(k) * 0.9)
    img.save(os.path.join(FRAMES_OUT, f"{index:05d}.png"))
    return index


def main():
    os.makedirs(FRAMES_OUT, exist_ok=True)
    for f in os.listdir(FRAMES_OUT):
        os.remove(os.path.join(FRAMES_OUT, f))
    jobs = []
    index = 0
    for shot in SHOTS:
        frames = sorted(int(f[2:6]) for f in os.listdir(os.path.join(VIDEO, shot)) if f.startswith("f_"))
        n = frames[-1]
        for i in frames:
            index += 1
            jobs.append((shot, i, n, index))
    with Pool(int(os.environ.get("MOG_JOBS", "6"))) as pool:
        for k, _ in enumerate(pool.imap_unordered(frame_job, jobs, chunksize=4)):
            if k % 50 == 0:
                print("frames", k, "/", len(jobs), flush=True)
    w, h = Image.open(os.path.join(FRAMES_OUT, "00001.png")).size
    scale = [] if (w, h) == (1920, 1080) else ["-vf", "scale=1920:1080:flags=lanczos"]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i",
                    os.path.join(FRAMES_OUT, "%05d.png"), *scale, "-c:v", "libx264", "-preset", "slow", "-crf", "15",
                    "-pix_fmt", "yuv420p", "-movflags", "+faststart", FINAL], check=True)
    print("Video:", FINAL, len(jobs), "frames")


if __name__ == "__main__":
    main()
