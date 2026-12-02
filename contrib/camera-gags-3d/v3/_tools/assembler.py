#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Assemble des fragments de v3/_tmp/frag/ en un fichier de v3 (l'ancienne version est copiée dans v3/_tmp/sauvegardes/).
Usage : assembler.py <chemin relatif à v3> <fragment> [<fragment> ...]"""
import hashlib
import os
import shutil
import sys
import time

V3 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cible = os.path.abspath(os.path.join(V3, sys.argv[1]))
if not cible.startswith(V3 + "/"):
    sys.exit("refus : cible hors de v3/")
data = b"".join(open(os.path.join(V3, "_tmp", "frag", f), "rb").read() for f in sys.argv[2:])
if os.path.exists(cible):
    os.makedirs(os.path.join(V3, "_tmp", "sauvegardes"), exist_ok=True)
    shutil.copy2(cible, os.path.join(V3, "_tmp", "sauvegardes", os.path.basename(cible) + "." + time.strftime("%H%M%S")))
os.makedirs(os.path.dirname(cible), exist_ok=True)
open(cible, "wb").write(data)
print("%s : %d octets md5 %s (%d fragments)" % (sys.argv[1], len(data), hashlib.md5(data).hexdigest(), len(sys.argv) - 2))
