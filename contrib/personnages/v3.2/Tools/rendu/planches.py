#!/usr/bin/env python3
"""Assemble les APERÇUS v3.2 (bandeau « APERÇU » sur chaque image) : personnages, portraits avant/après (v3.1 → v3.2),
planche comparative, figurines, réactions, radeau.
Usage : python3 planches.py <rendus Cycles v3.2> <rendus Cycles v3.1 (perso_*.png)> <dossier apercus v3.2> <Resources v3.1> <Resources v3.2>"""
import sys, os, json
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figurines_2d as FG
RAW, RAW31, OUT, RES31, RES32 = sys.argv[1:6]
os.makedirs(OUT, exist_ok=True)
FB = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"; FR = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
def font(p, s):
    try: return ImageFont.truetype(p, s)
    except OSError: return ImageFont.load_default()
IDS = ["capitaineMasterBaitLaVerge", "professeurDufrane", "ginger", "maryAnn", "danielSan", "samLeToucan"]
NOMS = dict(zip(IDS, FG.NOMS))
R31 = json.load(open(os.path.join(RES31, "personnages/resume.json")))["personnages"]
R32 = json.load(open(os.path.join(RES32, "personnages/resume.json")))["personnages"]
PIED = "Tetris Gilligan · contrib/personnages/v3.2 · APERÇU non contractuel : rendu Cycles, pas le shader du jeu (Metal non vérifié)"

def bandeau(im, titre, pied=PIED, marge=False):
    im = im.convert("RGB"); W, H = im.size; s = max(14, min(W // 50, 26))
    if marge:
        c = Image.new("RGB", (W, H + int(s * 2.6) + int(s * 1.6)), (255, 255, 255)); c.paste(im, (0, int(s * 2.6))); im = c; H = im.height
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([0, 0, W, int(s * 2.6)], fill=(40, 44, 52, 220))
    fa = font(FB, int(s * 1.6)); d.text((s, int(s * 0.35)), "APERÇU", font=fa, fill=(255, 205, 60))
    x = s + d.textlength("APERÇU", font=fa) + s
    d.text((x, int(s * 0.75)), titre, font=font(FR, int(s * 0.95)), fill=(255, 255, 255))
    fp = font(FR, int(s * 0.75)); d.rectangle([0, H - int(s * 1.6), W, H], fill=(255, 255, 255, 200))
    d.text((s * 0.6, H - int(s * 1.35)), pied, font=fp, fill=(30, 30, 30))
    return im

def etiquette(im, txt, s=22, bg=(0, 0, 0, 150)):
    im = im.copy(); d = ImageDraw.Draw(im, "RGBA"); f = font(FB, s); w = d.textlength(txt, font=f)
    d.rectangle([0, im.height - s - 16, im.width, im.height], fill=bg); d.text(((im.width - w) / 2, im.height - s - 10), txt, font=f, fill=(255, 255, 255))
    return im

def charge(p, size=None):
    im = Image.open(p).convert("RGB")
    return im.resize(size, Image.LANCZOS) if size else im

def tri(R, cid): return R[cid]["lod0"]["triangles"], R[cid]["lod1"]["triangles"], R[cid]["lod2"]["triangles"]

for f in ("apercu-comparaison-v2-v3.png", "apercu-comparaison-figurines-v3.png", "apercu-planche-v3.png"):   # aperçus v3.1 copiés : remplacés
    if os.path.exists(os.path.join(OUT, f)): os.remove(os.path.join(OUT, f))

persos = {c: charge(os.path.join(RAW, f"perso_{c}.png")) for c in IDS}
persos31 = {c: charge(os.path.join(RAW31, f"perso_{c}.png")) for c in IDS}
# 1) les 6 personnages v3.2
for c in IDS:
    bandeau(persos[c], f"{NOMS[c]} — v3.2 (doigts, visage, plis/coutures/bords), exporté par selftest-v3").save(os.path.join(OUT, f"apercu-personnage-{c}.png"), optimize=True)
# 2) portraits avant / après
PW, PH = 520, 565; CW, CH = 452, 565
for c in IDS:
    a31 = charge(os.path.join(RAW, f"portrait_v31_{c}.png"), (PW, PH)); a32 = charge(os.path.join(RAW, f"portrait_v32_{c}.png"), (PW, PH))
    c31 = persos31[c].resize((CW, CH), Image.LANCZOS); c32 = persos[c].resize((CW, CH), Image.LANCZOS)
    W = CW * 2 + PW * 2 + 30; im = Image.new("RGB", (W, PH + 120), (255, 255, 255)); d = ImageDraw.Draw(im)
    x = 0
    for img, lab, col in ((c31, "AVANT v3.1 — corps", (120, 60, 60, 170)), (a31, "AVANT v3.1 — visage", (120, 60, 60, 170)),
                          (a32, "APRÈS v3.2 — visage", (30, 100, 60, 170)), (c32, "APRÈS v3.2 — corps", (30, 100, 60, 170))):
        if lab.startswith("APRÈS") and x == CW + PW: x += 30
        im.paste(etiquette(img, lab, 18, col), (x, 0)); x += img.width
    t1, t2 = tri(R31, c), tri(R32, c)
    d.text((14, PH + 14), f"Triangles LOD haut / moyen / bas — v3.1 : {t1[0]:,} / {t1[1]:,} / {t1[2]:,}   →   v3.2 : {t2[0]:,} / {t2[1]:,} / {t2[2]:,}".replace(",", " "),
           font=font(FB, 19), fill=(20, 20, 20))
    d.text((14, PH + 48), f"Base (q = 1) v3.2 : {R32[c]['reference_triangles']:,} → LOD haut ×{R32[c]['facteur_lod0']}   ·   même caméra, même lumière, pose d'idle à t = 1 s".replace(",", " "),
           font=font(FR, 17), fill=(60, 60, 60))
    det = R32[c].get("details", {})
    d.text((14, PH + 78), ("Ajouts : " + ", ".join(det.get("traits_visage", [])) + (" · doigts 5/main" if "doigts" in det else "")
                           + " · plis : " + ", ".join(det.get("plis", [])) + " · bords : " + ", ".join(det.get("bords", [])))[:190],
           font=font(FR, 15), fill=(60, 60, 60))
    bandeau(im, f"{NOMS[c]} — portrait avant (v3.1) / après (v3.2)", marge=True).save(os.path.join(OUT, f"apercu-portrait-avant-apres-{c}.png"), optimize=True)
# 3) planche v3.2
cw, ch = 400, 500
pl = Image.new("RGB", (cw * 6, ch), (255, 255, 255))
for i, c in enumerate(IDS): pl.paste(etiquette(persos[c].resize((cw, ch), Image.LANCZOS), NOMS[c], 18), (cw * i, 0))
bandeau(pl, "Les 6 personnages v3.2", marge=True).save(os.path.join(OUT, "apercu-planche-v3.2.png"), optimize=True)
# 4) planche comparative v3.1 / v3.2 (portraits + corps)
pw, ph = 400, 435
cmp_ = Image.new("RGB", (cw * 6, ph * 2 + ch * 2 + 40), (255, 255, 255)); d = ImageDraw.Draw(cmp_)
for i, c in enumerate(IDS):
    cmp_.paste(etiquette(charge(os.path.join(RAW, f"portrait_v31_{c}.png"), (pw, ph)), "v3.1 — " + NOMS[c], 15, (120, 60, 60, 170)), (cw * i, 40))
    cmp_.paste(etiquette(charge(os.path.join(RAW, f"portrait_v32_{c}.png"), (pw, ph)), "v3.2 — " + NOMS[c], 15, (30, 100, 60, 170)), (cw * i, 40 + ph))
    cmp_.paste(etiquette(persos31[c].resize((cw, ch), Image.LANCZOS), "v3.1", 15, (120, 60, 60, 170)), (cw * i, 40 + 2 * ph))
    cmp_.paste(etiquette(persos[c].resize((cw, ch), Image.LANCZOS), "v3.2", 15, (30, 100, 60, 170)), (cw * i, 40 + 2 * ph + ch))
d.text((12, 8), "Rangées : visages v3.1 · visages v3.2 · corps v3.1 · corps v3.2 (même caméra et même lumière)", font=font(FR, 20), fill=(20, 20, 20))
bandeau(cmp_, "Planche comparative v3.1 → v3.2", marge=True).save(os.path.join(OUT, "apercu-comparaison-v3.1-v3.2.png"), optimize=True)
# 5) figurines / v3.2
fg = Image.new("RGB", (cw * 6, ch * 2 + 40), (255, 255, 255)); d = ImageDraw.Draw(fg)
for i, c in enumerate(IDS):
    f = FG.une(i, H=430, W=cw, Hc=ch).convert("RGB")
    fg.paste(etiquette(f, "figurine — " + NOMS[c], 16), (cw * i, 40))
    fg.paste(etiquette(persos[c].resize((cw, ch), Image.LANCZOS), "v3.2 — " + NOMS[c], 16), (cw * i, ch + 40))
d.text((12, 8), "Haut : figurines 2D RECONSTRUITES d'après le code GilliganMode.drawCharacter (pas une capture du jeu)   ·   Bas : v3.2",
       font=font(FR, 18), fill=(20, 20, 20))
bandeau(fg, "Figurines du jeu (reconstruites) / maillages v3.2", marge=True).save(os.path.join(OUT, "apercu-comparaison-figurines-v3.2.png"), optimize=True)
# 6) réactions (une pose clé par réaction)
rw, rh = 300, 372
REAC = [("tetris", "Tetris (t = 0,42 s)"), ("jello", "Jell-O (t = 0,55 s)"), ("seisme", "Séisme (t = 1,05 s)")]
rx = Image.new("RGB", (rw * 6 + 170, rh * 3), (255, 255, 255)); d = ImageDraw.Draw(rx)
for k, (r, lab) in enumerate(REAC):
    d.text((10, rh * k + rh // 2 - 30), lab.split(" (")[0], font=font(FB, 20), fill=(20, 20, 20))
    d.text((10, rh * k + rh // 2), "(" + lab.split(" (")[1], font=font(FR, 16), fill=(70, 70, 70))
    for i, c in enumerate(IDS):
        lab_c = NOMS[c] + (" — vue de côté (grue)" if (r, c) == ("seisme", "danielSan") else "")
        rx.paste(etiquette(charge(os.path.join(RAW, f"reaction_{r}_{c}.png"), (rw, rh)), lab_c, 13), (170 + rw * i, rh * k))
bandeau(rx, "Réactions v3.2 — une pose clé par réaction (PersoAnimation.matrices(…, reaction:, depuis:))", marge=True).save(os.path.join(OUT, "apercu-reactions-v3.2.png"), optimize=True)
# 7) radeau : 3 étapes (v3.2)
for k, (src, titre) in enumerate([("radeau_2-etirement", "Radeau 1/3 — Sam s'étire (p = 0,5) : le chandail rouge devient le boudin"),
                                  ("radeau_4-radeau-charge", "Radeau 2/3 — radeau chargé (p = 1) : les 5 passagers v3.2 sur les ancres"),
                                  ("radeau_5-desetirement", "Radeau 3/3 — dés-étirement (p ≈ 0,27) : retour vers le toucan debout")], 1):
    im = Image.open(os.path.join(RAW, src + ".png"))
    bandeau(im, titre).save(os.path.join(OUT, f"apercu-radeau-{k}-{src.split('_', 1)[1].split('-', 1)[1]}.png"), optimize=True)
print(sorted(os.listdir(OUT)))
