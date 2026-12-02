#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Mesure en jeu : prise en charge de fenetres_gags-correctif.json (fenêtres jouables multiples), dans mesure.py,
gen_exemple.py (option --correctif) et test_mesure.py (1 test). Sauvegardes dans v3/_tmp/sauvegardes/. Usage : edit_mesure_correctif.py"""
import os
import shutil
import sys
import time

V3 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ME = os.path.join(V3, "mesure-en-jeu")
SV = os.path.join(V3, "_tmp", "sauvegardes")
os.makedirs(SV, exist_ok=True)
FR = sys.argv[1] if len(sys.argv) > 1 else os.path.join(V3, "_tmp", "frag")


def lire(n):
    return open(os.path.join(ME, n), encoding="utf-8").read()


def ecrire(n, s):
    shutil.copy2(os.path.join(ME, n), os.path.join(SV, "%s.%s" % (n, time.strftime("%H%M%S"))))
    open(os.path.join(ME, n), "w", encoding="utf-8").write(s)
    print("modifié : mesure-en-jeu/%s" % n)


def frag(n):
    return open(os.path.join(FR, n), encoding="utf-8").read()


# 1) mesure.py : bloc par gag remplacé (de « jeu = … » jusqu'à « return lignes_phases, lignes_gags » exclu)
s = lire("mesure.py")
a = s.index('    jeu = fen["fenetre_lentille_jeu"]\n')
b = s.index("    return lignes_phases, lignes_gags\n")
s = s[:a] + frag("mc.bloc") + s[b:]
ecrire("mesure.py", s)

# 2) gen_exemple.py : temps lentille par LensWindow (copie Python) si --correctif
s = lire("gen_exemple.py")
for x, y in [("def generer(chemin, avec_images=True, t0=20000.0):\n", frag("mc.gen") + "\n\ndef generer(chemin, avec_images=True, t0=20000.0, correctif=False):\n"),
             ('            lens = (histoire - 10.0) if (hist and 10.0 <= histoire < 20.0) else None\n',
              '            lens = lentille(histoire, correctif) if hist else None\n'),
             ('                lens = (histoire - 10.0) if 10.0 <= histoire < 20.0 else None\n',
              '                lens = lentille(histoire, correctif)\n'),
             ('    out = ["# EXEMPLE GÉNÉRÉ par gen_exemple.py — DONNÉES SYNTHÉTIQUES, PAS UNE MESURE DU JEU",\n',
              '    out = ["# EXEMPLE GÉNÉRÉ par gen_exemple.py — DONNÉES SYNTHÉTIQUES, PAS UNE MESURE DU JEU"\n'
              '           + (" (temps lentille avec correctif-duree-lentille.patch)" if correctif else ""),\n'),
             ('    generer(sys.argv[1], avec_images="--sans-images" not in sys.argv)\n',
              '    generer(sys.argv[1], avec_images="--sans-images" not in sys.argv, correctif="--correctif" in sys.argv)\n'),
             ("Usage : gen_exemple.py <fichier> [--sans-images]\n", "Usage : gen_exemple.py <fichier> [--sans-images] [--correctif]\n")]:
    if s.count(x) != 1:
        sys.exit("gen_exemple.py : motif introuvable %r" % x[:60])
    s = s.replace(x, y)
ecrire("gen_exemple.py", s)

# 3) test_mesure.py : test de la variante correctif, inséré avant le test du vrai journal
s = lire("test_mesure.py")
x = '    @unittest.skipUnless(os.access(os.environ.get("MESURE_JOURNAL_REEL", ""), os.R_OK), "MESURE_JOURNAL_REEL non défini")\n'
if s.count(x) != 1:
    sys.exit("test_mesure.py : motif introuvable")
s = s.replace(x, frag("mc.test") + "\n" + x)
ecrire("test_mesure.py", s)
