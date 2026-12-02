#!/usr/bin/env python3
"""Jalon E (Julien 10 h 18) : les personnages 3D v2 reprennent les couleurs des figurines du jeu (GilliganMode.drawCharacter).
Recoloration des tuiles 256² des atlas de Mardàmanger (texture conservée : tuile × (cible / moyenne)), motifs ajoutés
(vichy de Mary Ann, ceinture noire de Daniel San). Sources : contrib/personnages/v2 (lecture seule)."""
import numpy as np, sys
from PIL import Image
SRC, DST = sys.argv[1], sys.argv[2]
TS = 256
def tile_box(i): return ((i % 4) * TS, (i // 4) * TS)
# index de tuile = ordre de création dans tg_chars.py
PLAN = {
 "capitaineMasterBaitLaVerge": {2: (0.15, 0.25, 0.60),   # tricot → chemise bleu marine du jeu
                                3: (0.90, 0.85, 0.70),   # pantalon → kaki
                                7: (0.97, 0.97, 0.97),   # casquette → blanche (casquette de capitaine)
                                8: (0.05, 0.05, 0.10)},  # visière → noire
 "professeurDufrane": {2: (0.95, 0.95, 0.95),            # gilet → chemise blanche
                       4: (0.30, 0.30, 0.35),            # pantalon gris foncé
                       5: (0.10, 0.10, 0.10),            # souliers
                       7: (0.75, 0.75, 0.78),            # cheveux gris
                       8: (0.30, 0.30, 0.35),            # nœud
                       12: (0.20, 0.85, 0.30)},          # Jell-O vert
 "ginger": {2: (0.10, 0.55, 0.32),                       # robe → robe longue verte
            3: (0.85, 0.30, 0.12),                       # cheveux roux
            4: (0.08, 0.42, 0.25),                       # chapeau de paille → vert sombre assorti
            5: (0.95, 0.80, 0.30)},                      # ruban doré
 "maryAnn": {2: (0.95, 0.50, 0.60),                      # robe → haut rose (vichy ajouté)
             3: (0.25, 0.40, 0.75),                      # tablier → jean bleu
             4: (0.40, 0.25, 0.12)},                     # cheveux bruns (couettes)
 "danielSan": {2: (0.97, 0.97, 0.97),                    # camisole → kimono blanc
               3: (0.97, 0.97, 0.97),                    # short → pantalon blanc (+ ceinture noire)
               6: (0.85, 0.10, 0.12)},                   # casquette → bandeau rouge
 "samLeToucan": {1: (0.98, 0.98, 0.95),                  # plastron → bavette blanche
                 7: (1.00, 0.60, 0.10),                  # pattes orange
                 9: (0.85, 0.15, 0.12)},                 # bouée → chandail rouge
}
def lin(c): return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def srgb(c): return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.clip(c, 0, None), 1 / 2.4) - 0.055)
for cid, plan in PLAN.items():
    im = np.asarray(Image.open("%s/%s_atlas.png" % (SRC, cid)).convert("RGBA")).astype(np.float32) / 255
    for i, tgt in plan.items():
        x, y = tile_box(i)
        t = im[y:y + TS, x:x + TS, :3]
        L = lin(t)
        lum = (L * [0.2126, 0.7152, 0.0722]).sum(-1, keepdims=True)
        m = lum.mean() + 1e-4
        detail = np.clip(lum / m, 0.25, 2.2) ** 0.8               # relief du tissu conservé
        new = lin(np.array(tgt, np.float32)) * detail
        if cid == "samLeToucan" and i == 9:                       # bouée rayée → tricot rouge uni
            new = lin(np.array(tgt, np.float32)) * (0.85 + 0.15 * np.sin(np.arange(TS)[:, None, None] * 0.9))
        if cid == "maryAnn" and i == 2:                            # vichy : bandes blanches translucides
            g = np.zeros((TS, TS, 1), np.float32)
            g[(np.arange(TS) // 16) % 2 == 0, :, :] += 0.5; g[:, (np.arange(TS) // 16) % 2 == 0, :] += 0.5
            new = new * (1 - 0.45 * g) + 0.45 * g * lin(np.array([1, 1, 1], np.float32))
        if cid == "danielSan" and i == 3:                          # ceinture noire en haut du pantalon
            new[:28] = lin(np.array([0.05, 0.05, 0.05], np.float32)) * detail[:28]
        im[y:y + TS, x:x + TS, :3] = np.clip(srgb(np.clip(new, 0, 1)), 0, 1)
    Image.fromarray((im * 255 + 0.5).astype(np.uint8)).save("%s/%s_atlas.png" % (DST, cid))
    print(cid, "ok")
