#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Correctif durée lentille, appliqué UNIQUEMENT à une copie de l'arbre située dans v3/_tmp/ (déjà patchée v3).
Usage : edit_correctif.py <copie>  (dossier qui contient macos/). 09_correctif_check.command en tire le patch."""
import os
import shutil
import sys

V3 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
root = os.path.abspath(sys.argv[1])
if "/_tmp/" not in root + "/":
    sys.exit("refus : copie hors de v3/_tmp/")
G = os.path.join(root, "macos/Sources/BlocFugeur3D/Globe")
shutil.copyfile(os.path.join(V3, "Tests/CameraGags3DTests/LensWindow.swift"), os.path.join(G, "LensWindow.swift"))
p = os.path.join(G, "GilliganStory.swift")
s = open(p, encoding="utf-8").read()
a = "        if s >= StoryTimeline.lensStart && s < StoryTimeline.lensEnd { f.lensTime = s - StoryTimeline.lensStart }\n"
b = "        f.lensTime = LensWindow.lensTime(story: s)   // correctif durée lentille : vol stationnaire + tambours, ailes, sable, noir\n"
if s.count(a) != 1:
    sys.exit("motif lensTime introuvable (%d)" % s.count(a))
s = s.replace(a, b)
open(p, "w", encoding="utf-8").write(s)
# Les instants recopiés dans LensWindow doivent toujours exister dans l'arbre (sinon : refaire les ancrages).
g = open(os.path.join(root, "macos/Sources/BlocFugeur3D/CameraGags/GagCore.swift"), encoding="utf-8").read()
for txt, motif in [(s, "static let total: Float = 57"), (s, "lensStart: Float = 10, lensEnd: Float = 20"),
                   (s, "static let bonk: Float = 54.2"), (s, "static let sandHit: Float = 55.1"),
                   (s, "37.4 + Float(i) * 0.7, hook: \"fete-percussion\""), (s, "StoryCue(time: 56, hook: \"fondu\""),
                   (g, "drumHits: [Float] = [20.0, 20.6, 21.2, 21.6, 22.0, 22.3, 22.6, 22.8]"), (g, "buttImpact: Float = 23.9"),
                   (g, "sandImpact: Float = 25.75"), (g, "totalDuration: Float = 27.0")]:
    if motif not in txt:
        sys.exit("instant changé dans l'arbre : %r introuvable" % motif)
print("edit_correctif : LensWindow.swift ajouté, 1 ligne de GilliganStory.swift remplacée, 10 instants de l'arbre vérifiés")
