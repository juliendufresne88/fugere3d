#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Tests de mesure.py (unittest, bibliothèque standard). Fichiers temporaires dans v3/_tmp/mesure-tests/ (jamais /tmp).
Le test du vrai journal ne tourne que si MESURE_JOURNAL_REEL désigne un fichier lisible. Ce fichier est lu, jamais modifié."""
import csv
import datetime
import hashlib
import json
import os
import sys
import unittest

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
import mesure          # noqa: E402
import gen_exemple     # noqa: E402

TMP = os.path.join(os.path.dirname(ICI), "_tmp", "mesure-tests", datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f"))

# Ligne recopiée telle quelle du vrai journal /tmp/tg-gilligan.log (Mac de Julien, 26/11, 14:20), pour le format exact.
LIGNE_REELLE = ("20122.830 perf vol-stationnaire-gags (3456×2234) : 60.0 i/s moy, pire image 42.7 ms, 77 images > 20 ms sur 595, "
                "GPU moy 7.41 ms max 14.55 ms, triangles personnages max 38092")


def md5(p):
    with open(p, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


def lire_csv(p):
    with open(p, encoding="utf-8") as f:
        return list(csv.DictReader(f))


class TestMesure(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        os.makedirs(TMP, exist_ok=True)
        cls.ex = os.path.join(TMP, "journal-EXEMPLE.log")
        gen_exemple.generer(cls.ex)
        cls.out = os.path.join(TMP, "sortie-exemple")
        cls.md5_avant = md5(cls.ex)
        cls.rc = mesure.main(["--journal", cls.ex, "--sortie", cls.out])

    def test_format_ligne_reelle(self):
        m = mesure.RE_PERF.match(LIGNE_REELLE)
        self.assertIsNotNone(m)
        self.assertEqual(m.group("phase"), "vol-stationnaire-gags")
        self.assertEqual((m.group("w"), m.group("h")), ("3456", "2234"))
        self.assertEqual(float(m.group("fps")), 60.0)
        self.assertEqual(int(m.group("n")), 595)
        self.assertEqual(float(m.group("gpu")), 7.41)
        self.assertEqual(float(m.group("gpumax")), 14.55)

    def test_fenetres(self):
        fen = mesure.charger_fenetres()
        self.assertEqual(len(fen["gags"]), 16)
        self.assertEqual(len({g["gag"] for g in fen["gags"]}), 16)
        self.assertEqual(fen["fenetre_lentille_jeu"]["fin"], 10.0)

    def test_percentile(self):
        self.assertIsNone(mesure.percentile([], 50))
        self.assertEqual(mesure.percentile([5.0], 99), 5.0)
        self.assertAlmostEqual(mesure.percentile([1.0, 2.0, 3.0, 4.0], 50), 2.5)
        self.assertAlmostEqual(mesure.percentile(list(range(101)), 99), 99.0)

    def test_exemple_sorties(self):
        self.assertEqual(self.rc, 0)
        for n in ("phases.csv", "gags.csv", "MESURE.md"):
            self.assertTrue(os.path.isfile(os.path.join(self.out, n)), n)
        with open(os.path.join(self.out, "MESURE.md"), encoding="utf-8") as f:
            md = f.read()
        self.assertTrue(md.startswith("> **EXEMPLE"), "MESURE.md doit être étiqueté EXEMPLE dès la 1re ligne")
        self.assertEqual(md5(self.ex), self.md5_avant, "le journal ne doit pas être modifié")

    def test_exemple_valeurs_par_gag(self):
        g = {r["gag"]: r for r in lire_csv(os.path.join(self.out, "gags.csv"))}
        self.assertEqual(len(g), 16)
        self.assertAlmostEqual(float(g["baguette"]["fps_moy"]), 60.0, delta=0.2)
        self.assertAlmostEqual(float(g["pigeon"]["dt_max_ms"]), 42.0, places=3)       # pic voulu à 1,00 s
        self.assertAlmostEqual(float(g["raclette"]["dt_p99_ms"]), 25.0, places=3)     # 25 ms de 5,0 à 5,5 s
        self.assertAlmostEqual(float(g["raclette"]["gpu_moy_ms"]), 9.0, delta=0.05)   # +3 ms de 4,8 à 6,8 s
        self.assertAlmostEqual(float(g["baguette"]["dt_max_ms"]), 16.967, delta=0.01)
        self.assertEqual(int(g["raclette"]["images_sup_20ms"]), 20)                  # 0,5 s / 25 ms
        for n in ("tambours", "ailes", "sable", "noir"):
            self.assertTrue(g[n]["source"].startswith("hors jeu"), n)
            self.assertEqual(g[n]["fps_moy"], "")
        for n in ("pigeon", "vitre", "raclette", "reflet", "vitesse", "flash"):
            self.assertEqual(g[n]["source"], "perfimg (par image)", n)

    def test_exemple_phases_coherentes(self):
        ph = lire_csv(os.path.join(self.out, "phases.csv"))
        self.assertEqual([r["phase"] for r in ph][:2], ["stars", "zoom"])
        self.assertEqual(len(ph), 13)
        v = next(r for r in ph if r["phase"] == "vol-stationnaire-gags")
        self.assertAlmostEqual(float(v["duree_s"]), 10.0, delta=0.1)
        self.assertAlmostEqual(float(v["dt_p99_ms"]), 25.0, places=3)
        self.assertGreater(float(v["gpu_max_ms"]), 8.9)

    def test_journal_agrege_seul(self):
        j = os.path.join(TMP, "journal-EXEMPLE-sans-images.log")
        gen_exemple.generer(j, avec_images=False)
        o = os.path.join(TMP, "sortie-sans-images")
        self.assertEqual(mesure.main(["--journal", j, "--sortie", o]), 0)
        g = {r["gag"]: r for r in lire_csv(os.path.join(o, "gags.csv"))}
        self.assertTrue(g["raclette"]["source"].startswith("agrégé de la phase vol-stationnaire-gags"))
        self.assertEqual(g["raclette"]["dt_p99_ms"], "")
        self.assertNotEqual(g["raclette"]["fps_moy"], "")

    def test_deux_passes(self):
        j = os.path.join(TMP, "journal-EXEMPLE-deux-passes.log")
        gen_exemple.generer(j)
        with open(j, encoding="utf-8") as f:
            a = f.read()
        b = os.path.join(TMP, "b.log")
        gen_exemple.generer(b, t0=20100.0)
        with open(b, encoding="utf-8") as f:
            a += f.read()
        with open(j, "w", encoding="utf-8") as f:
            f.write(a)
        passes, ex, _ = mesure.lire_journal(j)
        self.assertTrue(ex)
        self.assertEqual(len(passes), 2)
        self.assertEqual([len(p.phases) for p in passes], [13, 13])
        o = os.path.join(TMP, "sortie-derniere")
        self.assertEqual(mesure.main(["--journal", j, "--sortie", o, "--passe", "derniere"]), 0)
        self.assertEqual({r["passe"] for r in lire_csv(os.path.join(o, "gags.csv"))}, {"2"})

    def test_correctif_duree_lentille(self):
        fen = os.path.join(ICI, "fenetres_gags-correctif.json")
        j = os.path.join(TMP, "journal-EXEMPLE-correctif.log")
        gen_exemple.generer(j, correctif=True)
        o = os.path.join(TMP, "sortie-correctif")
        self.assertEqual(mesure.main(["--journal", j, "--sortie", o, "--fenetres", fen]), 0)
        g = {r["gag"]: r for r in lire_csv(os.path.join(o, "gags.csv"))}
        for n in ("tambours", "ailes", "sable", "noir"):
            self.assertTrue(g[n]["source"].startswith("perfimg (par image)"), (n, g[n]["source"]))
            self.assertGreater(int(g[n]["images"]), 30, n)
        self.assertEqual((g["tambours"]["phase"], g["sable"]["phase"], g["noir"]["phase"]),
                         ("orbite-radeau+coup-de-fesses", "coup-de-fesses+fondu-noir", "fondu-noir"))
        self.assertNotIn("partiel", g["tambours"]["source"])
        self.assertEqual(g["pigeon"]["source"], "perfimg (par image)")
        j2 = os.path.join(TMP, "journal-EXEMPLE-correctif-sans-images.log")
        gen_exemple.generer(j2, avec_images=False, correctif=True)
        o2 = os.path.join(TMP, "sortie-correctif-sans-images")
        self.assertEqual(mesure.main(["--journal", j2, "--sortie", o2, "--fenetres", fen]), 0)
        g2 = {r["gag"]: r for r in lire_csv(os.path.join(o2, "gags.csv"))}
        self.assertTrue(g2["tambours"]["source"].startswith("agrégé de la phase orbite-radeau"))
        self.assertTrue(g2["noir"]["source"].startswith("agrégé de la phase fondu-noir"))

    @unittest.skipUnless(os.access(os.environ.get("MESURE_JOURNAL_REEL", ""), os.R_OK), "MESURE_JOURNAL_REEL non défini")
    def test_vrai_journal_lecture_seule(self):
        j = os.environ["MESURE_JOURNAL_REEL"]
        avant = (md5(j), os.stat(j).st_mtime, os.stat(j).st_size)
        with open(j, encoding="utf-8", errors="replace") as f:
            n_perf = sum(1 for l in f if mesure.RE_PERF.match(l.rstrip("\n")))
        o = os.path.join(TMP, "sortie-vrai-journal")
        self.assertEqual(mesure.main(["--journal", j, "--sortie", o]), 0)
        ph = lire_csv(os.path.join(o, "phases.csv"))
        self.assertEqual(len(ph), n_perf)
        self.assertEqual(avant, (md5(j), os.stat(j).st_mtime, os.stat(j).st_size), "le vrai journal a changé")


if __name__ == "__main__":
    unittest.main(verbosity=2)
