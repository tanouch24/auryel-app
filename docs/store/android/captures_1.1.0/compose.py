"""Captures Play Store légendées (1080x1920, 9:16) à partir des écrans du Samsung."""
import os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "raw")
OUT = os.path.join(HERE, "final")
FONTS = os.path.expanduser("~/Developer/auryel-app/fonts")
os.makedirs(OUT, exist_ok=True)

W, H = 1080, 1920
BG_TOP, BG_BOTTOM = (27, 18, 56), (16, 12, 22)
GOLD, CREAM = (228, 206, 136), (240, 233, 218)

serif = ImageFont.truetype(os.path.join(FONTS, "CormorantGaramond/CormorantGaramond-Variable.ttf"), 92)
try:
    serif.set_variation_by_name("SemiBold")
except Exception:
    pass

# (fichier, (haut, bas) à garder dans la capture 720x1600, légende sur 1 ou 2 lignes)
SHOTS = [
    ("s2.png", (70, 1385), ["Un guide qui se", "souvient de toi"]),
    ("s8.png", (150, 1505), ["Choisis ton guide,", "il garde le fil"]),
    ("s0.png", [(70, 660), (800, 970)], ["Ton ciel et ta pensée,", "chaque matin"]),
    ("s4.png", (70, 1505), ["Tire tes cartes,", "lis-les avec ton guide"]),
    ("s3.png", (70, 1385), ["Main, café, rêves,", "compatibilité…"]),
    ("s6.png", (70, 1385), ["Commence ta journée", "en douceur"]),
    ("s9.png", (95, 465), ["Ton guide jusque", "sur ton écran"]),
]


def background():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(BG_TOP[i] * (1 - t) + BG_BOTTOM[i] * t) for i in range(3)))
    rnd = random.Random(7)
    for _ in range(140):
        x, y, r = rnd.randrange(W), rnd.randrange(H), rnd.choice([1, 1, 1, 2])
        a = rnd.randrange(90, 220)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(a, a, min(255, a + 20)))
    halo = Image.new("L", (W, H), 0)
    ImageDraw.Draw(halo).ellipse([140, 300, 940, 1100], fill=70)
    halo = halo.filter(ImageFilter.GaussianBlur(160))
    img.paste(Image.new("RGB", (W, H), (59, 42, 122)), (0, 0), halo)
    return img


def rounded(im, radius):
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, im.size[0] - 1, im.size[1] - 1], radius, fill=255)
    out = Image.new("RGBA", im.size)
    out.paste(im, (0, 0), mask)
    return out, mask


for i, (name, rng, lines) in enumerate(SHOTS, 1):
    top, bottom = (rng, None) if isinstance(rng, list) else rng
    canvas = background()
    d = ImageDraw.Draw(canvas)
    y = 120
    for line in lines:
        w = d.textlength(line, font=serif)
        d.text(((W - w) / 2, y), line, font=serif, fill=GOLD)
        y += 104
    d.line([(W / 2 - 60, y + 22), (W / 2 + 60, y + 22)], fill=(198, 162, 78), width=2)

    src = Image.open(os.path.join(RAW, name)).convert("RGB")
    parts = top if isinstance(top, list) else [(top, bottom)]
    crops = [src.crop((0, a, 720, b)) for a, b in parts]
    shot = Image.new("RGB", (720, sum(c.height for c in crops)))
    yy = 0
    for c in crops:
        shot.paste(c, (0, yy)); yy += c.height
    max_w, max_h = 900, H - (y + 70) - 60
    scale = min(max_w / shot.width, max_h / shot.height)
    shot = shot.resize((int(shot.width * scale), int(shot.height * scale)), Image.LANCZOS)
    shot, mask = rounded(shot, 44)
    area_top = y + 70
    x0 = (W - shot.width) // 2
    y0 = area_top + max(0, (H - 60 - area_top - shot.height) // 2)
    # Liseré doré + ombre douce
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).rounded_rectangle([x0 - 4, y0 - 4, x0 + shot.width + 4, y0 + shot.height + 4], 48, fill=150)
    canvas.paste(Image.new("RGB", (W, H), (0, 0, 0)), (0, 0), glow.filter(ImageFilter.GaussianBlur(30)))
    ImageDraw.Draw(canvas).rounded_rectangle(
        [x0 - 3, y0 - 3, x0 + shot.width + 2, y0 + shot.height + 2], 47, outline=(169, 134, 58), width=3)
    canvas.paste(shot, (x0, y0), mask)
    path = os.path.join(OUT, f"auryel_{i:02d}.png")
    canvas.save(path, optimize=True)
    print(path, canvas.size)
