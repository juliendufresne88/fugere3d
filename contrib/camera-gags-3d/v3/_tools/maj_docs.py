#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Met à jour mesure-en-jeu/README.md (10 tests, variante correctif) et ajoute les résultats du correctif à TESTS-RESULTATS.md.
Sauvegardes dans _tmp/sauvegardes/. Usage : maj_docs.py"""
import hashlib, os, shutil, sys, time
V3 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def maj(rel, remplacements=(), ajout=""):
    p = os.path.join(V3, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in remplacements:
        if s.count(a) != 1:
            sys.exit("%s : motif introuvable %r" % (rel, a[:50]))
        s = s.replace(a, b)
    shutil.copy2(p, os.path.join(V3, "_tmp", "sauvegardes", os.path.basename(p) + "." + time.strftime("%H%M%S")))
    open(p, "w", encoding="utf-8").write(s + ajout)
    print("%s : md5 %s" % (rel, hashlib.md5((s + ajout).encode("utf-8")).hexdigest()))


A = "vérifie qu'elles sont identiques.\n"
B = A + ("\nAvec `correctif-duree-lentille.patch` (voir `../CORRECTIF-DUREE-LENTILLE.md`), ces 4 gags sont joués. Mesurer alors avec\n"
         "`./mesurer.sh --fenetres fenetres_gags-correctif.json` : cette variante décrit les 4 fenêtres jouables et le moment de\n"
         "l'histoire de chaque gag. Un gag joué sur plusieurs fenêtres a une phase du type `orbite-radeau+coup-de-fesses`.\n")
maj("mesure-en-jeu/README.md", [
    (A, B),
    ("- `./tester.sh` : 9 tests unittest", "- `./tester.sh` : 10 tests unittest (dont 1 pour la variante correctif)"),
    ("| `fenetres_gags.json` | fenêtres des 16 gags (temps lentille) et fenêtre lentille du jeu |\n",
     "| `fenetres_gags.json` | fenêtres des 16 gags (temps lentille) et fenêtre lentille du jeu |\n"
     "| `fenetres_gags-correctif.json` | variante pour un jeu avec `correctif-duree-lentille.patch` (4 fenêtres jouables) |\n")])
maj("TESTS-RESULTATS.md", ajout="""
## Correctif durée lentille (26/11, 15:26–15:33)

- `correctif-duree-lentille.patch` : 51 lignes, md5 `5d1ec4cad39b9f1ef289d674bb836049`, 2 fichiers
  (ajout de `Globe/LensWindow.swift`, 1 ligne remplacée dans `Globe/GilliganStory.swift`). Option et calendrier : `CORRECTIF-DUREE-LENTILLE.md`.
- `_tools/09_correctif_check.command` (15:31–15:32, journal `_logs/09_correctif_check.log`), copies dans `_tmp/correctif-153121/` :
  integration.patch v3 sur les 3 copies : 0 ; dry-run du correctif sur l'arbre actuel + v3 : 0 ; application : 0 ;
  résultat identique à la référence ; dry-run en lecture seule sur l'arbre réel sans v3 : 0 ;
  `integration-mesure.patch` toujours applicable après le correctif : 0 ; **compilation release de la copie : 0** (54,7 s, rien n'est lancé).
- `swift test` (15:33) : **« Test run with 41 tests in 5 suites passed »**, dont la suite « Correctif durée lentille » (7 tests).
  Le premier essai, à 15:32, avait échoué à la compilation (`#require` imbriqué) ; c'est corrigé par `_tools/fix_require.py`.
- `mesure-en-jeu/tester.sh` (15:30) : 10 tests unittest OK (dont `test_correctif_duree_lentille`), `mesurer.sh` OK de bout en bout,
  vrai journal inchangé.
""")
