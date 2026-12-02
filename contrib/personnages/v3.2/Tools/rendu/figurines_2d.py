#!/usr/bin/env python3
"""Reconstruction APPROXIMATIVE des 6 figurines 2D du jeu, d'après le code de GilliganMode.drawCharacter
(~/TetrisGilligan/macos/Sources/BlocFugeur3D/GilliganMode.swift, lu en lecture seule le 26 nov. 2026).
Mêmes proportions et couleurs que le code ; « tgSphere » et « drawJelloCube » sont imités (dégradé, cube vert).
Ce n'est PAS une capture du jeu. Usage : python3 figurines_2d.py <sortie.png> [hauteur_px]"""
import sys
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

def col(c, a=1.0): return tuple(int(round(255 * max(0, min(1, v)))) for v in c) + (int(255 * a),)

def sphere(img, box, c):
    """Imitation de tgSphere : ellipse avec dégradé radial (reflet en haut à gauche)."""
    x0, y0, x1, y1 = [float(v) for v in box]
    if x1 < x0: x0, x1 = x1, x0
    if y1 < y0: y0, y1 = y1, y0
    w, h = max(1, int(x1 - x0) + 2), max(1, int(y1 - y0) + 2)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy, rx, ry = (x1 - x0) / 2, (y1 - y0) / 2, max((x1 - x0) / 2, 0.5), max((y1 - y0) / 2, 0.5)
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    m = np.clip((1 - d) * min(rx, ry) / 1.2, 0, 1)
    hl = np.sqrt(((xx - cx * 0.6) / rx) ** 2 + ((yy - cy * 0.55) / ry) ** 2)
    k = np.clip(1.25 - 0.55 * hl, 0.55, 1.25)
    rgb = np.clip(np.array(c)[None, None] * k[..., None] + 0.12 * np.clip(0.5 - hl, 0, 1)[..., None], 0, 1)
    tile = Image.fromarray(np.concatenate([(rgb * 255).astype(np.uint8), (m * 255).astype(np.uint8)[..., None]], -1), "RGBA")
    img.alpha_composite(tile, (int(x0), int(y0)))

def rect(d, x, y, w, h, c): d.rectangle([x, y, x + w, y + h], fill=col(c))
def rrect(d, x, y, w, h, r, c): d.rounded_rectangle([x, y, x + w, y + h], radius=r, fill=col(c))

def figurine(img, who, cx, fy, h):
    d = ImageDraw.Draw(img)
    skin = [(0.96, 0.75, 0.6), (0.95, 0.78, 0.65), (0.98, 0.8, 0.68), (0.95, 0.76, 0.6), (0.85, 0.66, 0.5), (0, 0, 0)][who]
    if who == 5:
        sphere(img, (cx - h * .17, fy - h * .62, cx + h * .17, fy - h * .12), (0.12, 0.12, 0.14))
        sphere(img, (cx - h * .15, fy - h * .42, cx + h * .15, fy - h * .18), (0.85, 0.15, 0.12))
        sphere(img, (cx - h * .1, fy - h * .6, cx + h * .1, fy - h * .44), (0.98, 0.98, 0.95))
        sphere(img, (cx - h * .13, fy - h * .86, cx + h * .13, fy - h * .60), (0.12, 0.12, 0.14))
        bx, by = cx + h * .06, fy - h * .78
        sphere(img, (bx, by, bx + h * .34, by + h * .13), (1, 0.6, 0.1))
        sphere(img, (bx + h * .34 - h * .08, by + h * .02, bx + h * .34, by + h * .10), (0.9, 0.2, 0.1))
        d = ImageDraw.Draw(img)
        d.ellipse([cx - h * .02, fy - h * .79, cx + h * .05, fy - h * .72], fill=col((1, 1, 1)))
        d.ellipse([cx + h * .005, fy - h * .775, cx + h * .04, fy - h * .74], fill=col((0, 0, 0)))
        sphere(img, (cx - h * .17, fy - h * .9, cx + h * .17, fy - h * .82), (0.97, 0.97, 0.93))
        sphere(img, (cx - h * .1, fy - h * .98, cx + h * .1, fy - h * .85), (0.97, 0.97, 0.93))
        d = ImageDraw.Draw(img)
        rect(d, cx - h * .08, fy - h * .13, h * .03, h * .13, (1, 0.6, 0.1)); rect(d, cx + h * .05, fy - h * .13, h * .03, h * .13, (1, 0.6, 0.1))
        return
    outfit = [(0.15, 0.25, 0.6), (0.95, 0.95, 0.95), (0.1, 0.6, 0.35), (0.95, 0.5, 0.6), (0.97, 0.97, 0.97)][who]
    legs = [(0.9, 0.85, 0.7), (0.3, 0.3, 0.35), (0.1, 0.6, 0.35), (0.25, 0.4, 0.75), (0.97, 0.97, 0.97)][who]
    wide = 1.25 if who == 0 else 1
    lc = tuple(v * 0.85 for v in legs)
    if who == 2:
        d.polygon([(cx - h * .09, fy - h * .5), (cx + h * .09, fy - h * .5), (cx + h * .17, fy), (cx - h * .17, fy)], fill=col((0.1, 0.55, 0.32)))
    else:
        rrect(d, cx - h * .09, fy - h * .4, h * .075, h * .4, h * .03, lc); rrect(d, cx + h * .015, fy - h * .4, h * .075, h * .4, h * .03, lc)
    body = (cx - h * .14 * wide, fy - h * .72, cx + h * .14 * wide, fy - h * .34)
    sphere(img, body, outfit); d = ImageDraw.Draw(img)
    if who == 3:   # carreaux vichy (35 % blanc) dans l'ellipse du corps
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0)); od = ImageDraw.Draw(ov)
        gx = body[0]
        while gx < body[2]: od.rectangle([gx, body[1], gx + h * .025, body[3]], fill=(255, 255, 255, 89)); gx += h * .05
        gy = body[1]
        while gy < body[3]: od.rectangle([body[0], gy, body[2], gy + h * .025], fill=(255, 255, 255, 89)); gy += h * .05
        mk = Image.new("L", img.size, 0); ImageDraw.Draw(mk).ellipse(body, fill=255)
        ov.putalpha(Image.fromarray(np.minimum(np.asarray(ov.getchannel("A")), np.asarray(mk))))
        img.alpha_composite(ov); d = ImageDraw.Draw(img)
    if who == 4:
        midy = (body[1] + body[3]) / 2
        rect(d, body[0] + h * .02, midy + h * .05, body[2] - body[0] - h * .04, h * .035, (0.05, 0.05, 0.05))
    ay = fy - h * .62
    sphere(img, (body[0] - h * .06, ay, body[0] + h * .02, ay + h * .28), outfit)
    sphere(img, (body[2] - h * .02, ay, body[2] + h * .06, ay + h * .28), outfit)
    hx0, hy0, hw, hh = cx - h * .12, fy - h * .97, h * .24, h * .26
    if who == 2: sphere(img, (hx0 - h * .05, hy0 - h * .03 + h * .05, hx0 + hw + h * .05, hy0 + hh + h * .03 + h * .05), (0.85, 0.3, 0.12))
    if who == 3:
        sphere(img, (hx0 - h * .06, hy0 + hh / 2, hx0 + h * .02, hy0 + hh / 2 + h * .16), (0.4, 0.25, 0.12))
        sphere(img, (hx0 + hw - h * .02, hy0 + hh / 2, hx0 + hw + h * .06, hy0 + hh / 2 + h * .16), (0.4, 0.25, 0.12))
    sphere(img, (hx0, hy0, hx0 + hw, hy0 + hh), skin); d = ImageDraw.Draw(img)
    d.ellipse([cx - h * .06, hy0 + h * .1, cx - h * .025, hy0 + h * .14], fill=col((0.1, 0.1, 0.15)))
    d.ellipse([cx + h * .025, hy0 + h * .1, cx + h * .06, hy0 + h * .14], fill=col((0.1, 0.1, 0.15)))
    d.ellipse([cx - h * .035, hy0 + h * .18, cx + h * .035, hy0 + h * .198], fill=col((0.6, 0.15, 0.15)))
    if who == 0:
        sphere(img, (hx0 - h * .02, hy0 - h * .04, hx0 + hw + h * .02, hy0 + h * .06), (0.97, 0.97, 0.97)); d = ImageDraw.Draw(img)
        rect(d, hx0 - h * .01, hy0 + h * .045, hw + h * .06, h * .022, (0.05, 0.05, 0.1))
        d.ellipse([cx - h * .018, hy0 - h * .015, cx + h * .018, hy0 + h * .021], fill=col((0.95, 0.75, 0.2)))
    elif who == 1:
        lw = max(2, int(h * .008))
        d.ellipse([cx - h * .075, hy0 + h * .085, cx - h * .01, hy0 + h * .15], outline=col((0.1, 0.1, 0.1)), width=lw)
        d.ellipse([cx + h * .01, hy0 + h * .085, cx + h * .075, hy0 + h * .15], outline=col((0.1, 0.1, 0.1)), width=lw)
        sphere(img, (hx0 - h * .02, hy0 - h * .02, hx0 + h * .07, hy0 + h * .06), (0.75, 0.75, 0.78))
        sphere(img, (hx0 + hw - h * .07, hy0 - h * .02, hx0 + hw + h * .02, hy0 + h * .06), (0.75, 0.75, 0.78))
        # drawJelloCube (imité) : cube vert translucide tenu à droite du corps
        jx, jy = body[2], ay + h * .17
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0)); od = ImageDraw.Draw(ov)
        od.rounded_rectangle([jx, jy, jx + h * .14, jy + h * .14], radius=h * .02, fill=(51, 217, 77, 210)); img.alpha_composite(ov)
        d = ImageDraw.Draw(img)
    elif who == 2:
        d.ellipse([cx + h * .045, hy0 + h * .165, cx + h * .057, hy0 + h * .177], fill=col((0.2, 0.1, 0.05)))
    elif who == 4:
        rect(d, hx0, hy0 + h * .045, hw, h * .03, (0.85, 0.1, 0.12)); rect(d, hx0 + hw - h * .01, hy0 + h * .05, h * .08, h * .018, (0.85, 0.1, 0.12))

NOMS = ["Capitaine Master-Bait LaVerge", "Professeur Dufrane", "Ginger", "Mary Ann", "Daniel San", "Sam le toucan"]
def planche(H=560, cell=380):
    img = Image.new("RGBA", (cell * 6, int(H * 1.15)), (232, 240, 250, 255))
    for w in range(6):
        figurine(img, w, cell * w + cell / 2, H * 1.1, H * (0.8 if w == 5 else 1))
    return img

def une(who, H=900, W=640, Hc=1000):
    img = Image.new("RGBA", (W, Hc), (232, 240, 250, 255))
    figurine(img, who, W / 2, Hc * 0.95, H * (0.8 if who == 5 else 1)); return img

if __name__ == "__main__":
    planche().convert("RGB").save(sys.argv[1])
