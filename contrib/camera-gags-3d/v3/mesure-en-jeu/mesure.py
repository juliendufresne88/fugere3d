#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Mesure en jeu des gags 3D (contrib/camera-gags-3d/v3/mesure-en-jeu). Python 3.9+, bibliothèque standard seulement.

Lit le journal du jeu EN LECTURE SEULE. Ce journal est écrit par tgLog (macos/Sources/BlocFugeur3D/GilliganMode.swift),
ajouté à la fin de /tmp/tg-gilligan.log. Chaque ligne commence par CACurrentMediaTime() en secondes, avec 3 décimales.
Deux sortes de lignes sont exploitées :
  1) « perf <phase> (<l>×<h>) : <i/s> i/s moy, pire image <ms> ms, <n> images > 20 ms sur <N>, GPU moy <ms> ms max <ms> ms,
     triangles personnages max <n> ». GlobePerf (Globe/GlobeScene.swift) l'écrit à chaque changement de phase, sans réglage.
     Ce sont des agrégats par phase : la première image de chaque phase n'y est pas comptée.
  2) « perfimg phase=… k=… t=… dt_ms=… gpu_ms=… lentille=… histoire=… », une ligne par image. Elles n'existent qu'avec le patch
     optionnel integration-mesure.patch et TG_PERF_IMAGES=1. Elles donnent les vrais p1/p99 par gag.
Sorties : phases.csv, gags.csv et MESURE.md dans --sortie. Le script ne lance ni ne tue aucun processus.
"""
import argparse
import csv
import datetime
import json
import math
import os
import re
import sys

ICI = os.path.dirname(os.path.abspath(__file__))

PHASES = ["idle", "stars", "zoom", "orbit", "descent", "arrivee-ile", "vol-stationnaire-gags", "plage-naufrages",
          "seisme-sauvetage", "orbite-radeau", "debarquement-banc", "orbite-sam", "coup-de-fesses", "fondu-noir", "finished"]

RE_PERF = re.compile(r"^(?P<ts>\d+(?:\.\d+)?) perf (?P<phase>\S+) \((?P<w>\d+)×(?P<h>\d+)\) : (?P<fps>[\d.]+|inf|nan) i/s moy, "
                     r"pire image (?P<worst>[\d.]+) ms, (?P<slow>\d+) images > 20 ms sur (?P<n>\d+), "
                     r"GPU moy (?P<gpu>[\d.]+) ms max (?P<gpumax>[\d.]+) ms, triangles personnages max (?P<tris>\d+)\s*$")
RE_IMG = re.compile(r"perfimg phase=(?P<phase>\S+) k=(?P<k>\d+) t=(?P<t>[\d.]+) dt_ms=(?P<dt>[\d.]+) gpu_ms=(?P<gpu>[\d.]+|na) "
                    r"lentille=(?P<lens>-?[\d.]+|na) histoire=(?P<story>-?[\d.]+|na)")
RE_TS = re.compile(r"^(?P<ts>\d+\.\d+) (?P<msg>.*)$")


def percentile(xs, p):
    """Interpolation linéaire, la même que G3DStats.percentile (G3DHarnessUtil) et numpy par défaut ; liste vide → None."""
    if not xs:
        return None
    s = sorted(xs)
    if len(s) == 1:
        return s[0]
    r = min(max(p, 0.0), 100.0) / 100.0 * (len(s) - 1)
    lo = int(math.floor(r))
    hi = min(len(s) - 1, lo + 1)
    return s[lo] + (s[hi] - s[lo]) * (r - lo)


def charger_fenetres(chemin=None):
    with open(chemin or os.path.join(ICI, "fenetres_gags.json"), "r", encoding="utf-8") as f:
        return json.load(f)


class Passe:
    """Une partie de l'histoire, de « stars » (ou de la première phase vue) à « fondu-noir »."""
    def __init__(self, numero):
        self.numero = numero
        self.phases = []      # dicts issus de RE_PERF
        self.images = []      # dicts issus de RE_IMG
        self.reperes = []     # (ts, message) : lignes « gags 3D : … »
        self.debut_ts = None

    def derniere_phase_index(self):
        if not self.phases:
            return -1
        p = self.phases[-1]["phase"]
        return PHASES.index(p) if p in PHASES else -1


def lire_journal(chemin):
    """Lecture seule. Retourne (passes, est_exemple, nb_lignes)."""
    passes = []
    courante = None
    exemple = False
    n = 0
    dernier_ts = None
    with open(chemin, "r", encoding="utf-8", errors="replace") as f:
        for ligne in f:
            n += 1
            ligne = ligne.rstrip("\n")
            if ligne.startswith("#"):
                if "EXEMPLE" in ligne:
                    exemple = True
                continue
            m = RE_PERF.match(ligne)
            if m:
                d = {k: m.group(k) for k in ("phase", "w", "h")}
                d.update(ts=float(m.group("ts")), fps=float(m.group("fps")), worst_ms=float(m.group("worst")),
                         slow=int(m.group("slow")), n=int(m.group("n")), gpu_moy_ms=float(m.group("gpu")),
                         gpu_max_ms=float(m.group("gpumax")), tris=int(m.group("tris")))
                idx = PHASES.index(d["phase"]) if d["phase"] in PHASES else -1
                nouvelle = courante is None
                if courante is not None:
                    if idx >= 0 and idx <= courante.derniere_phase_index():
                        nouvelle = True
                    if courante.phases and dernier_ts is not None and (d["ts"] < dernier_ts or d["ts"] - dernier_ts > 600):
                        nouvelle = True
                if nouvelle:
                    courante = Passe(len(passes) + 1)
                    passes.append(courante)
                courante.phases.append(d)
                dernier_ts = d["ts"]
                continue
            m = RE_IMG.search(ligne)
            if m and courante is not None:
                courante.images.append(dict(phase=m.group("phase"), k=int(m.group("k")), t=float(m.group("t")),
                                            dt_ms=float(m.group("dt")),
                                            gpu_ms=None if m.group("gpu") == "na" else float(m.group("gpu")),
                                            lens=None if m.group("lens") == "na" else float(m.group("lens")),
                                            story=None if m.group("story") == "na" else float(m.group("story"))))
                continue
            m = RE_TS.match(ligne)
            if m and "gags 3D" in m.group("msg"):
                # le repère précède souvent la première ligne perf de la passe : on le garde pour la passe suivante si besoin
                if courante is None or courante.derniere_phase_index() >= PHASES.index("fondu-noir"):
                    courante = Passe(len(passes) + 1)
                    passes.append(courante)
                courante.reperes.append((float(m.group("ts")), m.group("msg")))
    return [p for p in passes if p.phases], exemple, n


def stats_images(imgs):
    dts = [i["dt_ms"] for i in imgs]
    gpus = [i["gpu_ms"] for i in imgs if i["gpu_ms"] is not None]
    if not dts:
        return None
    somme = sum(dts)
    return dict(images=len(dts), duree_s=somme / 1000.0, fps_moy=len(dts) / (somme / 1000.0) if somme > 0 else None,
                dt_moy_ms=somme / len(dts), dt_p1_ms=percentile(dts, 1), dt_p50_ms=percentile(dts, 50),
                dt_p99_ms=percentile(dts, 99), dt_max_ms=max(dts), images_sup_20ms=sum(1 for d in dts if d > 20.0),
                fps_p1=(1000.0 / percentile(dts, 99)) if percentile(dts, 99) else None,
                gpu_images=len(gpus), gpu_moy_ms=(sum(gpus) / len(gpus)) if gpus else None,
                gpu_p99_ms=percentile(gpus, 99), gpu_max_ms=max(gpus) if gpus else None)


def analyser(passe, fen):
    """Retourne (lignes_phases, lignes_gags) pour une passe."""
    lignes_phases = []
    for d in passe.phases:
        imgs = [i for i in passe.images if i["phase"] == d["phase"]]
        si = stats_images(imgs) if imgs else None
        lignes_phases.append(dict(
            passe=passe.numero, phase=d["phase"], taille="%s×%s" % (d["w"], d["h"]), fin_ts=d["ts"],
            images=d["n"], duree_s=(d["n"] / d["fps"]) if d["fps"] > 0 else None, fps_moy=d["fps"], pire_image_ms=d["worst_ms"],
            images_sup_20ms=d["slow"], gpu_moy_ms=d["gpu_moy_ms"], gpu_max_ms=d["gpu_max_ms"], triangles_max=d["tris"],
            dt_p1_ms=si["dt_p1_ms"] if si else None, dt_p99_ms=si["dt_p99_ms"] if si else None,
            gpu_p99_ms=si["gpu_p99_ms"] if si else None, source="perf (agrégé)" + (" + perfimg" if si else "")))
    jeu = fen["fenetre_lentille_jeu"]
    phase_l = fen["phase_lentille"]
    # fenêtres jouables en temps lentille : « fenetres_jeu » (variante correctif) ou la seule fenêtre du vol stationnaire
    jouables = [(w["lentille_debut"], w["lentille_fin"], w["phase"]) for w in fen.get("fenetres_jeu", [])] \
        or [(jeu["debut"], jeu["fin"], phase_l)]
    texte_j = ", ".join("%g–%g s" % (a, b) for a, b, _ in jouables)
    aggs = {d["phase"]: d for d in passe.phases}
    avec_images = any(i["lens"] is not None for i in passe.images)
    lignes_gags = []
    for g in fen["gags"]:
        parts = [(max(g["debut"], a), min(g["fin"], b), ph) for a, b, ph in jouables if min(g["fin"], b) > max(g["debut"], a)]
        joue = sum(b - a for a, b, _ in parts)
        phases_g = []
        for _, _, ph in parts:
            if ph not in phases_g:
                phases_g.append(ph)
        base = dict(passe=passe.numero, gag=g["gag"], debut_lentille_s=g["debut"], fin_lentille_s=g["fin"],
                    debut_histoire_s=g.get("histoire_debut", g["debut"] + fen["decalage_histoire"]),
                    fin_histoire_s=g.get("histoire_fin", g["fin"] + fen["decalage_histoire"]), phase="+".join(phases_g) or "—")
        vide = dict(images=None, duree_s=None, fps_moy=None, fps_p1=None, dt_moy_ms=None, dt_p1_ms=None, dt_p50_ms=None,
                    dt_p99_ms=None, dt_max_ms=None, images_sup_20ms=None, gpu_moy_ms=None, gpu_p99_ms=None, gpu_max_ms=None)
        duree = g["fin"] - g["debut"]
        partiel = "" if joue >= duree - 1e-6 else " ; partiel : %.2f s jouées sur %.2f s" % (joue, duree)
        if not parts:
            base.update(vide, source="hors jeu : aucune partie du gag dans les fenêtres jouables (%s)" % texte_j)
        elif avec_images:
            imgs = [i for i in passe.images if i["lens"] is not None and g["debut"] <= i["lens"] < g["fin"]]
            si = stats_images(imgs)
            if si:
                si.pop("gpu_images", None)
                base.update(vide)
                base.update(si, source="perfimg (par image)" + partiel)
            else:
                base.update(vide, source="perfimg présent mais aucune image dans la fenêtre")
        elif phases_g[0] in aggs:
            agg = aggs[phases_g[0]]
            base.update(vide)
            base.update(fps_moy=agg["fps"], dt_max_ms=agg["worst_ms"], gpu_moy_ms=agg["gpu_moy_ms"], gpu_max_ms=agg["gpu_max_ms"],
                        source="agrégé de la phase %s (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch)%s"
                        % (phases_g[0], partiel))
        else:
            base.update(vide, source="phase %s absente du journal" % phases_g[0])
        lignes_gags.append(base)
    return lignes_phases, lignes_gags


COLS_PHASES = ["passe", "phase", "taille", "fin_ts", "images", "duree_s", "fps_moy", "pire_image_ms", "images_sup_20ms",
               "dt_p1_ms", "dt_p99_ms", "gpu_moy_ms", "gpu_p99_ms", "gpu_max_ms", "triangles_max", "source"]
COLS_GAGS = ["passe", "gag", "debut_lentille_s", "fin_lentille_s", "debut_histoire_s", "fin_histoire_s", "phase", "images", "duree_s",
             "fps_moy", "fps_p1", "dt_moy_ms", "dt_p1_ms", "dt_p50_ms", "dt_p99_ms", "dt_max_ms", "images_sup_20ms",
             "gpu_moy_ms", "gpu_p99_ms", "gpu_max_ms", "source"]


def fmt(v, nd=2):
    if v is None:
        return ""
    if isinstance(v, float):
        if math.isnan(v) or math.isinf(v):
            return ""
        return "%.*f" % (nd, v)
    return str(v)


def ecrire_csv(chemin, cols, lignes):
    with open(chemin, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(cols)
        for l in lignes:
            w.writerow([fmt(l.get(c), 3) for c in cols])


def md_table(cols, titres, lignes):
    out = ["| " + " | ".join(titres) + " |", "|" + "|".join("---" for _ in titres) + "|"]
    for l in lignes:
        out.append("| " + " | ".join((fmt(l.get(c)) or "—") for c in cols) + " |")
    return out


def ecrire_md(chemin, journal, exemple, etiquette, passes, resultats, nlignes):
    L = []
    if exemple:
        L += ["> **EXEMPLE — journal SYNTHÉTIQUE généré par gen_exemple.py. Ces chiffres ne sont PAS une mesure du jeu.**", ""]
    L += ["# Mesure en jeu des gags 3D", "",
          "- Journal lu (lecture seule) : `%s` (%d lignes)" % (journal, nlignes),
          "- Analyse faite le %s" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
          "- Passes trouvées : %d" % len(passes)]
    if etiquette:
        L.append("- Étiquette : %s" % etiquette)
    L += ["", "Temps d'image = intervalle CPU entre deux images (GlobePerf). « fps p1 » = 1000 / p99 des temps d'image "
          "(le 1 % d'images les plus lentes). GPU = gpuEndTime − gpuStartTime du command buffer de l'image.", ""]
    for p, (lp, lg) in zip(passes, resultats):
        L += ["## Passe %d" % p.numero, ""]
        if p.reperes:
            L += ["Repères du journal :"] + ["- `%.3f %s`" % r for r in p.reperes] + [""]
        L += ["### Par gag (temps lentille ; histoire = lentille + 10 s)", ""]
        L += md_table(["gag", "debut_lentille_s", "fin_lentille_s", "images", "fps_moy", "fps_p1", "dt_p1_ms", "dt_p50_ms", "dt_p99_ms",
                       "dt_max_ms", "images_sup_20ms", "gpu_moy_ms", "gpu_p99_ms", "gpu_max_ms", "source"],
                      ["gag", "début s", "fin s", "images", "i/s moy", "i/s p1", "dt p1 ms", "dt p50 ms", "dt p99 ms", "dt max ms",
                       "> 20 ms", "GPU moy ms", "GPU p99 ms", "GPU max ms", "source"], lg)
        L += ["", "### Par phase", ""]
        L += md_table(["phase", "taille", "images", "duree_s", "fps_moy", "pire_image_ms", "images_sup_20ms", "dt_p1_ms", "dt_p99_ms",
                       "gpu_moy_ms", "gpu_p99_ms", "gpu_max_ms", "triangles_max", "source"],
                      ["phase", "taille", "images", "durée s", "i/s moy", "pire ms", "> 20 ms", "dt p1 ms", "dt p99 ms",
                       "GPU moy ms", "GPU p99 ms", "GPU max ms", "triangles max", "source"], lp)
        L.append("")
    if exemple:
        L += ["> **EXEMPLE — données synthétiques, pas une mesure du jeu.**", ""]
    with open(chemin, "w", encoding="utf-8") as f:
        f.write("\n".join(L) + "\n")


def main(argv=None):
    ap = argparse.ArgumentParser(description="Mesure en jeu des gags 3D à partir du journal du jeu (lecture seule).")
    ap.add_argument("--journal", default="/tmp/tg-gilligan.log")
    ap.add_argument("--sortie", required=True, help="dossier de sortie (créé si besoin)")
    ap.add_argument("--passe", default="toutes", help="« toutes », « derniere » ou un numéro")
    ap.add_argument("--etiquette", default="", help="texte libre recopié dans MESURE.md (ex. « v3, profondeur prêtée »)")
    ap.add_argument("--fenetres", default=None, help="fenetres_gags.json (par défaut, celui du dossier du script)")
    a = ap.parse_args(argv)
    fen = charger_fenetres(a.fenetres)
    passes, exemple, n = lire_journal(a.journal)
    if not passes:
        print("aucune ligne « perf » dans %s : le jeu a-t-il traversé au moins une phase du globe ?" % a.journal, file=sys.stderr)
        return 3
    if a.passe == "derniere":
        passes = passes[-1:]
    elif a.passe != "toutes":
        passes = [p for p in passes if p.numero == int(a.passe)]
    os.makedirs(a.sortie, exist_ok=True)
    resultats = [analyser(p, fen) for p in passes]
    ecrire_csv(os.path.join(a.sortie, "phases.csv"), COLS_PHASES, [l for lp, _ in resultats for l in lp])
    ecrire_csv(os.path.join(a.sortie, "gags.csv"), COLS_GAGS, [l for _, lg in resultats for l in lg])
    ecrire_md(os.path.join(a.sortie, "MESURE.md"), a.journal, exemple, a.etiquette, passes, resultats, n)
    nimg = sum(len(p.images) for p in passes)
    print("%s%d passe(s), %d lignes perf, %d lignes perfimg → %s" % ("EXEMPLE : " if exemple else "", len(passes),
          sum(len(p.phases) for p in passes), nimg, a.sortie))
    if nimg == 0:
        print("note : pas de lignes perfimg → par gag, seuls les agrégats de la phase vol-stationnaire-gags (pas de p1/p99).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
