# Icônes des trois lanceurs (dessinées par code, aucune image externe).
import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
S = 1024
FONT = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"

def squircle_mask(pad=100, r=185):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle([pad, pad, S - pad, S - pad], r, fill=255)
    return m

def vgrad(top, bot, size=(S, S)):
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for y in range(size[1]):
        t = y / (size[1] - 1)
        d.line([(0, y), (size[0], y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bot)))
    return im

def stars(im, n, seed, box=(100, 100, 924, 924)):
    rnd = random.Random(seed); d = ImageDraw.Draw(im)
    for _ in range(n):
        x = rnd.randint(box[0], box[2]); y = rnd.randint(box[1], box[3]); r = rnd.choice([1, 1, 2, 2, 3])
        c = rnd.randint(170, 255); d.ellipse([x - r, y - r, x + r, y + r], fill=(c, c, 255))

def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)

def iso_cube(d, cx, cy, s, col, outline=(20, 20, 35)):
    # cube isométrique : sommet du haut au point (cx, cy)
    h = s * 0.5
    top = [(cx, cy), (cx + s, cy + h), (cx, cy + 2 * h), (cx - s, cy + h)]
    left = [(cx - s, cy + h), (cx, cy + 2 * h), (cx, cy + 2 * h + s), (cx - s, cy + h + s)]
    right = [(cx + s, cy + h), (cx, cy + 2 * h), (cx, cy + 2 * h + s), (cx + s, cy + h + s)]
    d.polygon(left, fill=shade(col, 0.72), outline=outline, width=5)
    d.polygon(right, fill=shade(col, 0.52), outline=outline, width=5)
    d.polygon(top, fill=shade(col, 1.12), outline=outline, width=5)

def label(im, text, fill, band):
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([150, 772, 874, 880], 40, fill=band)
    f = ImageFont.truetype(FONT, 78)
    w = d.textlength(text, font=f)
    while w > 680:
        f = ImageFont.truetype(FONT, f.size - 4); w = d.textlength(text, font=f)
    d.text(((S - w) / 2 + 4, 826 + 4), text, font=f, fill=(0, 0, 0), anchor="lm")
    d.text(((S - w) / 2, 826), text, font=f, fill=fill, anchor="lm")

def finish(art, border):
    mask = squircle_mask()
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh.paste((0, 0, 0, 150), (0, 0), mask.filter(ImageFilter.GaussianBlur(18)).transform((S, S), Image.AFFINE, (1, 0, 0, 0, 1, -14)))
    out = Image.alpha_composite(out, sh)
    a = art.convert("RGBA"); a.putalpha(mask)
    out = Image.alpha_composite(out, a)
    d = ImageDraw.Draw(out)
    d.rounded_rectangle([100, 100, 924, 924], 185, outline=border, width=14)
    # reflet en haut
    gl = Image.new("L", (S, S), 0); ImageDraw.Draw(gl).ellipse([60, -420, 964, 430], fill=38)
    gl = ImageChops.multiply(gl, mask)
    out = Image.alpha_composite(out, Image.merge("RGBA", [Image.new("L", (S, S), 255)] * 3 + [gl]))
    return out

# 1) Bloc Fugère 3D : pile de blocs isométriques + bloc qui s'échappe vers le haut, ciel de nuit
def bloc():
    im = vgrad((18, 22, 60), (70, 30, 90)); stars(im, 70, 1)
    d = ImageDraw.Draw(im)
    s = 92
    cols = {"r": (235, 70, 70), "j": (250, 200, 50), "b": (60, 150, 245), "v": (80, 205, 110), "m": (190, 90, 230)}
    # pile (ordre de dessin arrière → avant)
    pile = [(-1, 0, 0, "b"), (0, -1, 0, "b"), (0, 0, 0, "r"), (1, 0, 0, "j"), (0, 1, 0, "v"), (-1, 1, 0, "v"),
            (1, -1, 0, "m"), (0, 0, 1, "r"), (-1, 0, 1, "j"), (1, 0, 1, "b")]
    def pos(i, j, k):
        return 512 + (i - j) * s, 520 + (i + j) * s * 0.5 - k * s
    for i, j, k, c in sorted(pile, key=lambda p: (p[2], p[0] + p[1])):
        x, y = pos(i, j, k); iso_cube(d, x, y, s, cols[c])
    # bloc fugueur : en haut à droite, traînées de mouvement
    fx, fy = 700, 175
    for n in range(4):
        y0 = fy + 72 * 2 + 25 + n * 34
        d.line([(fx - 40 + n * 6, y0), (fx - 40 + n * 6, y0 + 24)], fill=(255, 240, 160), width=10)
        d.line([(fx + 40 - n * 6, y0), (fx + 40 - n * 6, y0 + 24)], fill=(255, 240, 160), width=10)
    iso_cube(d, fx, fy, 72, (255, 150, 40))
    label(im, "BLOC FUGÈRE 3D", (255, 236, 120), (25, 20, 50))
    return finish(im, (255, 200, 60))

# 2) Tetris Gilligan : île tropicale (palmier) + pièces en T et en L qui tombent du ciel vers la mer
def gilligan():
    im = vgrad((255, 170, 90), (120, 200, 240), (S, 600))
    full = Image.new("RGB", (S, S)); full.paste(im, (0, 0))
    full.paste(vgrad((40, 150, 200), (10, 70, 130), (S, S - 600)), (0, 600))
    d = ImageDraw.Draw(full)
    d.ellipse([600, 250, 800, 450], fill=(255, 230, 120))  # soleil
    for k in range(5):
        y = 640 + k * 28; d.arc([150 + k * 40, y, 330 + k * 40, y + 30], 200, 340, fill=(160, 220, 245), width=6)
    d.ellipse([300, 540, 760, 700], fill=(240, 210, 140))  # île
    d.ellipse([330, 560, 730, 640], fill=(250, 225, 160))
    # tronc
    pts = [(520 + 22 * math.sin(t / 45) - t * 0.25, 600 - t * 1.0) for t in range(0, 300, 6)]
    for (x, y) in pts: d.ellipse([x - 20, y - 12, x + 20, y + 12], fill=(140, 90, 45), outline=(100, 60, 30), width=3)
    tx, ty = pts[-1]
    for ang in (-160, -120, -60, -20, 20, 200):
        a = math.radians(ang)
        ex, ey = tx + 190 * math.cos(a), ty + 90 * math.sin(a) + 40
        mx, my = (tx + ex) / 2, min(ty, ey) - 40
        d.line([(tx, ty), (mx, my), (ex, ey)], fill=(40, 140, 60), width=34, joint="curve")
    d.ellipse([tx - 22, ty - 8, tx + 22, ty + 30], fill=(110, 70, 35))
    # pièces qui tombent (blocs carrés à reflet)
    def cell(x, y, c, q=58):
        d.rounded_rectangle([x, y, x + q, y + q], 10, fill=c, outline=(30, 30, 40), width=5)
        d.rectangle([x + 10, y + 10, x + q - 22, y + 18], fill=shade(c, 1.35))
    q = 58
    for (a, b) in [(0, 0), (1, 0), (2, 0), (1, 1)]: cell(170 + a * q, 150 + b * q, (190, 80, 220))  # T
    for (a, b) in [(0, 0), (0, 1), (0, 2), (1, 2)]: cell(760 + a * q, 300 + b * q, (250, 150, 40))  # L
    for (a, b) in [(0, 0), (1, 0), (0, 1), (1, 1)]: cell(330 + a * q, 360 + b * q, (240, 210, 50))  # O
    label(full, "TETRIS GILLIGAN", (255, 255, 255), (0, 90, 120))
    return finish(full, (255, 230, 120))

# 3) Pong 3D : terrain en perspective dans l'espace, Terre au fond, deux raquettes et balle lumineuse
def pong():
    im = vgrad((5, 5, 20), (20, 20, 60)); stars(im, 140, 3)
    d = ImageDraw.Draw(im)
    # Terre
    ex, ey, er = 512, 250, 150
    earth = Image.new("RGBA", (S, S), (0, 0, 0, 0)); de = ImageDraw.Draw(earth)
    de.ellipse([ex - er - 18, ey - er - 18, ex + er + 18, ey + er + 18], fill=(90, 160, 255, 70))
    de.ellipse([ex - er, ey - er, ex + er, ey + er], fill=(30, 90, 200, 255))
    rnd = random.Random(7)
    for _ in range(9):
        cx = ex + rnd.randint(-110, 110); cy = ey + rnd.randint(-110, 110); w = rnd.randint(40, 90); h = rnd.randint(25, 60)
        de.ellipse([cx - w, cy - h, cx + w, cy + h], fill=(60, 160, 80, 255))
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).ellipse([ex - er, ey - er, ex + er, ey + er], fill=255)
    inner = earth.copy(); inner.putalpha(ImageChops.multiply(inner.getchannel("A"), m))
    halo = Image.new("RGBA", (S, S), (0, 0, 0, 0)); ImageDraw.Draw(halo).ellipse([ex - er - 18, ey - er - 18, ex + er + 18, ey + er + 18], fill=(90, 160, 255, 70))
    im = Image.alpha_composite(im.convert("RGBA"), halo.filter(ImageFilter.GaussianBlur(10)))
    im = Image.alpha_composite(im, inner)
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0)); ImageDraw.Draw(sh).ellipse([ex - er + 70, ey - er - 30, ex + er + 90, ey + er + 30], fill=(0, 0, 20, 150))
    sh.putalpha(ImageChops.multiply(sh.getchannel("A"), m)); im = Alpha = Image.alpha_composite(im, sh)
    d = ImageDraw.Draw(im)
    # terrain en perspective
    court = [(330, 430), (694, 430), (900, 760), (124, 760)]
    d.polygon(court, fill=(20, 60, 110), outline=(120, 230, 255), width=8)
    d.line([(512, 430), (512, 760)], fill=(120, 230, 255), width=5)
    for t in (0.33, 0.66):
        y = 430 + 330 * t; xl = 330 - 206 * t; xr = 694 + 206 * t
        d.line([(xl, y), (xr, y)], fill=(70, 150, 200), width=3)
    # raquettes (blocs 3D)
    def paddle(x, y, w, h, dz, col):
        d.polygon([(x, y), (x + w, y), (x + w + dz, y - dz), (x + dz, y - dz)], fill=shade(col, 1.2))
        d.polygon([(x + w, y), (x + w + dz, y - dz), (x + w + dz, y + h - dz), (x + w, y + h)], fill=shade(col, 0.6))
        d.rectangle([x, y, x + w, y + h], fill=col, outline=(20, 20, 30), width=4)
    paddle(395, 455, 70, 26, 14, (255, 90, 90))
    paddle(520, 680, 150, 46, 22, (80, 220, 140))
    # balle lumineuse + traînée
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0)); dg = ImageDraw.Draw(glow)
    for k in range(6):
        bx, by, br = 470 + k * 22, 520 + k * 22, 10 + k * 3
        dg.ellipse([bx - br, by - br, bx + br, by + br], fill=(255, 250, 200, 40 + k * 30))
    dg.ellipse([592 - 60, 652 - 60 - 22, 592 + 60, 652 + 60 - 22], fill=(255, 240, 150, 120))
    im = Image.alpha_composite(im, glow.filter(ImageFilter.GaussianBlur(8)))
    d = ImageDraw.Draw(im)
    d.ellipse([592 - 28, 630 - 28, 592 + 28, 630 + 28], fill=(255, 255, 230), outline=(255, 200, 80), width=5)
    label(im, "PONG 3D", (140, 240, 255), (10, 20, 60))
    return finish(im, (120, 230, 255))

if __name__ == "__main__":
    import sys, os
    out = sys.argv[1]
    for name, fn in (("blocfugere", bloc), ("gilligan", gilligan), ("pong", pong)):
        fn().save(os.path.join(out, f"icone-{name}-1024.png"))
