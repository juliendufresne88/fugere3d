#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""LensWindowTests.swift : #require imbriqué (refusé par le compilateur) séparé en deux lignes. Sauvegarde dans _tmp/sauvegardes/."""
import hashlib, os, shutil, time
V3 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
p = os.path.join(V3, "Tests/CameraGags3DTests/LensWindowTests.swift")
s = open(p, encoding="utf-8").read()
a = '            let g = try #require(G3DGag(rawValue: try #require(e["gag"] as? String)))\n'
b = '            let nom = try #require(e["gag"] as? String)\n            let g = try #require(G3DGag(rawValue: nom))\n'
assert s.count(a) == 1, "motif introuvable"
shutil.copy2(p, os.path.join(V3, "_tmp/sauvegardes/LensWindowTests.swift." + time.strftime("%H%M%S")))
open(p, "w", encoding="utf-8").write(s.replace(a, b))
print("LensWindowTests.swift corrigé, md5 " + hashlib.md5(open(p, "rb").read()).hexdigest())
