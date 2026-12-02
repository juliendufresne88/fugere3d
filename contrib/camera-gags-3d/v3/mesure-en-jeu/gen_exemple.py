#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Génère un journal d'EXEMPLE (données SYNTHÉTIQUES, pas une mesure) au format exact de tgLog + GlobePerf
(+ lignes perfimg du patch optionnel integration-mesure.patch). Il sert aux tests de mesure.py.
Usage : gen_exemple.py <fichier> [--sans-images] [--correctif]
Valeurs voulues : 60 i/s (16,667 ms ± 0,3), un pic de 42 ms à t lentille ≈ 1,00 s (flash), 25 ms par image de 5,0 à 5,5 s,
GPU 6 ms (+3 ms de 4,8 à 6,8 s, raclette), GPU « na » pour les 2 dernières images de chaque phase (encore en vol)."""
import sys

PRE = [("stars", 2.0), ("zoom", 2.0), ("orbit", 3.0), ("descent", 2.0)]
HIST = [("arrivee-ile", 10.0), ("vol-stationnaire-gags", 10.0), ("plage-naufrages", 3.0), ("seisme-sauvetage", 14.0),
        ("orbite-radeau", 6.0), ("debarquement-banc", 5.0), ("orbite-sam", 5.0), ("coup-de-fesses", 3.0), ("fondu-noir", 1.0)]


# Copie Python de LensWindow.swift (correctif-duree-lentille.patch) : (temps d'histoire, temps lentille)
ANCRES = [[(10.0, 0.0), (20.0, 10.0)],
          [(37.4 + i * 0.7, h) for i, h in enumerate([20.0, 20.6, 21.2, 21.6, 22.0, 22.3, 22.6, 22.8])] + [(42.55, 23.05)],
          [(53.35, 23.05), (54.2, 23.9), (55.1, 25.75), (56.0, 26.0), (57.0, 27.0)]]


def lentille(s, correctif=False):
    """Temps lentille du jeu au temps d'histoire s : vol stationnaire seul, ou les 3 fenêtres du correctif."""
    for w in (ANCRES if correctif else ANCRES[:1]):
        if w[0][0] <= s < w[-1][0] or (w[-1][0] >= 57.0 and w[0][0] <= s <= w[-1][0]):
            i = 0
            while i + 2 < len(w) and s >= w[i + 1][0]:
                i += 1
            (a, la), (b, lb) = w[i], w[i + 1]
            return la + (lb - la) * min(max((s - a) / (b - a), 0.0), 1.0)
    return None


def generer(chemin, avec_images=True, t0=20000.0, correctif=False):
    out = ["# EXEMPLE GÉNÉRÉ par gen_exemple.py — DONNÉES SYNTHÉTIQUES, PAS UNE MESURE DU JEU"
           + (" (temps lentille avec correctif-duree-lentille.patch)" if correctif else ""),
           "%.3f gags 3D : profondeur de la scène prêtée (v3) [EXEMPLE]" % (t0 - 1.0)]
    now = t0
    k = 0
    histoire = 0.0
    phases = [(p, d, False) for p, d in PRE] + [(p, d, True) for p, d in HIST]
    for p, duree, hist in phases:
        rows = []
        fin = now + duree
        premiere = True
        while now < fin:
            lens = lentille(histoire, correctif) if hist else None
            dt = 16.667 + ((k * 37) % 7 - 3) * 0.1
            if lens is not None and abs(lens - 1.0) < 0.008:
                dt = 42.0
            if lens is not None and 5.0 <= lens < 5.5:
                dt = 25.0
            gpu = 6.0 + (3.0 if (lens is not None and 4.8 <= lens < 6.8) else 0.0)
            now += dt / 1000.0
            if hist:
                histoire += dt / 1000.0
                lens = lentille(histoire, correctif)
            if premiere:
                premiere = False      # GlobePerf : la première image d'une phase n'est pas comptée
            else:
                rows.append([p, k, now, dt, gpu, lens, histoire if hist else None])
            k += 1
        for r in rows[-2:]:
            r[4] = None               # GPU encore en vol au changement de phase
        n = len(rows)
        sdt = sum(r[3] for r in rows) / 1000.0
        g = [r[4] for r in rows if r[4] is not None]
        out.append("%.3f perf %s (3456×2234) : %.1f i/s moy, pire image %.1f ms, %d images > 20 ms sur %d, GPU moy %.2f ms max %.2f ms, "
                   "triangles personnages max %d" % (now, p, n / sdt, max(r[3] for r in rows), sum(1 for r in rows if r[3] > 20.0), n,
                                                    sum(g) / len(g), max(g), 38092))
        if avec_images:
            bloc = ["perfimg phase=%s k=%d t=%.4f dt_ms=%.3f gpu_ms=%s lentille=%s histoire=%s"
                    % (r[0], r[1], r[2], r[3], "na" if r[4] is None else "%.3f" % r[4], "na" if r[5] is None else "%.3f" % r[5],
                       "na" if r[6] is None else "%.3f" % r[6]) for r in rows]
            bloc[0] = "%.3f %s" % (now, bloc[0])
            out += bloc
    out.append("# FIN DE L'EXEMPLE (synthétique)")
    with open(chemin, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(64)
    generer(sys.argv[1], avec_images="--sans-images" not in sys.argv, correctif="--correctif" in sys.argv)
    print("journal d'EXEMPLE écrit : %s" % sys.argv[1])
