#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Ajoute la sous-commande « planche-julien » à Sources/g3d-tools/main.swift (v3). Copie de sauvegarde dans v3/_tmp/."""
import os
import shutil
import sys
import time

V3 = os.path.expanduser("~/TetrisGilligan/contrib/camera-gags-3d/v3")
p = os.path.join(V3, "Sources/g3d-tools/main.swift")
s = open(p, encoding="utf-8").read()
if "planche-julien" in s:
    print("déjà fait"); sys.exit(0)
shutil.copy2(p, os.path.join(V3, "_tmp", "main.swift.avant-planche-julien-%s" % time.strftime("%H%M%S")))
for a, b in [("<sons|captures|sonde|captures-v3>", "<sons|captures|sonde|captures-v3|planche-julien>"),
             ('    case "captures-v3": try capturesV3()\n',
              '    case "captures-v3": try capturesV3()\n    case "planche-julien": try plancheJulien(root: root, log: log)\n')]:
    n = s.count(a)
    if n < 1:
        sys.exit("motif introuvable : %r" % a)
    s = s.replace(a, b)
open(p, "w", encoding="utf-8").write(s)
print("main.swift : sous-commande planche-julien ajoutée")
