#!/usr/bin/env python3
"""Régénère Sources/PersonnagesV3/PersoComptes.swift à partir de Resources/personnages/resume.json (et des comptes de plage).
Usage : python3 generer_comptes.py <racine v3>"""
import sys, json, os, re
root = sys.argv[1]
R = json.load(open(os.path.join(root, "Resources/personnages/resume.json")))["personnages"]
P = json.load(open(os.path.join(root, "Resources/plage/plage_resume.json")))
src = os.path.join(root, "Sources/PersonnagesV3/PersoComptes.swift")
old = open(src).read()
lines = ",\n".join(f'        "{k}": PersoComptes(avant: {v["reference_triangles"]}, haut: {v["lod0"]["triangles"]}, moyen: {v["lod1"]["triangles"]}, bas: {v["lod2"]["triangles"]})' for k, v in R.items())
new = re.sub(r"(personnages: \[String: PersoComptes\] = \[\n)(.*?)(,?\n    \])", lambda m: m.group(1) + lines + ",\n    ]", old, flags=re.S)
open(src, "w").write(new)
print(new)
