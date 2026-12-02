#!/usr/bin/env python3
"""Vérifie que la couleur moyenne des tuiles d'atlas v3 correspond aux couleurs des figurines du jeu
(GilliganMode.drawCharacter, valeurs reprises dans tg_chars.FIG). Usage : python3 verifier_couleurs.py [Resources/personnages]"""
import sys, os, json, numpy as np
from PIL import Image
ici = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(ici, "..", "generateur"))
import tg_chars as CH
d = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ici, "..", "..", "Resources", "personnages")
R = json.load(open(os.path.join(d, "resume.json")))["personnages"]
PAIRES = {   # tuile de l'atlas → clé de couleur de la figurine
    "capitaineMasterBaitLaVerge": {"chandail_bleu": "haut", "pantalon_beige": "jambes", "casquette_blanche": "casquette", "visiere_noire": "visiere", "peau": "peau"},
    "professeurDufrane": {"chemise_blanche": "haut", "pantalon_fonce": "jambes", "cheveux_gris": "cheveux", "peau": "peau"},
    "ginger": {"robe_verte": "robe", "cheveux_roux": "cheveux", "peau": "peau"},
    "maryAnn": {"haut_rose": "haut", "jean": "jambes", "cheveux_bruns": "cheveux", "peau": "peau"},
    "danielSan": {"haut_blanc": "haut", "pantalon_blanc": "jambes", "ceinture_noire": "ceinture", "bandeau_rouge": "bandeau", "peau": "peau"},
    "samLeToucan": {"plumes_noires": "corps", "chandail_rouge": "chandail", "bavette_blanche": "bavette", "bob_blanc": "bob", "pattes": "pattes"},
}
TOL = 0.10   # écart RVB moyen max (0–1) par canal
# v3.1 : tuiles à quadrillage léger (figurine). On compare les carreaux roses purs à la couleur de la figurine, la moyenne
# à la couleur attendue après mélange avec le blanc, et on exige que les croisements soient nettement plus clairs.
VICHY = {("maryAnn", "haut_rose")} if CH.VICHY_HAUT_MARY_ANN else set()
ok = tot = 0
for cid, paires in PAIRES.items():
    im = np.asarray(Image.open(os.path.join(d, f"{cid}_atlas.png")).convert("RGB"), np.float32) / 255
    T = im.shape[0] // 4; P = int(8 * T / 256)
    for tile, cle in paires.items():
        i = R[cid]["tuiles"].index(tile); r, c = divmod(i, 4)
        m = im[r * T + P:(r + 1) * T - P, c * T + P:(c + 1) * T - P].reshape(-1, 3).mean(0)
        h = CH.FIG[cid][cle].lstrip("#"); ref = np.array([int(h[k:k + 2], 16) / 255 for k in (0, 2, 4)])
        if (cid, tile) in VICHY:
            tu = im[r * T:(r + 1) * T, c * T:(c + 1) * T]; mk = CH.vichy_masque(T)
            inner = np.zeros_like(mk, bool); inner[P:T - P, P:T - P] = True
            rose = tu[(mk == 0) & inner].mean(0); croix = tu[(mk >= CH.VICHY_FORCE - 1e-6) & inner].mean(0)
            er = np.abs(rose - ref).max(); tot += 1; ok += er <= TOL
            print(f"{'OK ' if er <= TOL else 'ÉCHEC'} {cid:28s} {tile + ' (rose)':18s} moyenne {'#%02x%02x%02x' % tuple((rose * 255).round().astype(int))} figurine #{h}  écart {er:.3f}")
            dc = float((croix - rose).mean()); bon = 0.04 <= dc <= 0.20; tot += 1; ok += bon
            print(f"{'OK ' if bon else 'ÉCHEC'} {cid:28s} {tile + ' (vichy)':18s} croisements plus clairs de {dc:.3f} (attendu 0,04 à 0,20 : léger mais visible)")
            mb = float(mk[inner].mean()); ref = ref * (1 - mb) + mb   # moyenne attendue : rose mêlé de blanc
        e = np.abs(m - ref).max(); tot += 1; ok += e <= TOL
        print(f"{'OK ' if e <= TOL else 'ÉCHEC'} {cid:28s} {tile:18s} moyenne {'#%02x%02x%02x' % tuple((m * 255).round().astype(int))} figurine #{h}  écart {e:.3f}")
print(f"{ok}/{tot} couleurs conformes aux figurines (tolérance {TOL})")
sys.exit(0 if ok == tot else 1)
