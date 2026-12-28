#!/usr/bin/env python3
"""Copie au build les 120 MP3 ElevenLabs (v1 et v2) dans le bundle.
Usage : elevenlabs-integrer.py --review audio-review --app "Bloc Fugère 3D - Gilligan.app"
Les deux versions sont toujours embarquées. choix.json (même partiel) est recopié
pour un éventuel choix élément par élément ; v1 reste le défaut.
Sorties : 0 = copié ; 2 = mapping ou fichiers manquants (rien copié)."""
import argparse, json, os, shutil, sys

def charger_mapping(review):
    path = os.path.join(review, "mapping-integration.json")
    if not os.path.exists(path):
        return [], ["mapping-integration.json absent"]
    try:
        items = json.load(open(path, encoding="utf-8"))["items"]
    except Exception as e:
        return [], ["mapping-integration.json illisible : %s" % e]
    if not items:
        return [], ["mapping vide"]
    return items, []

def lire_choix(review, items):
    """Retourne (table partielle v1/v2, avertissements). Jamais bloquant."""
    path = os.path.join(review, "choix.json")
    if not os.path.exists(path):
        return {}, ["choix.json absent : réglage global seulement (v1 par défaut)"]
    try:
        table = json.load(open(path, encoding="utf-8")).get("choix")
    except Exception as e:
        return {}, ["choix.json illisible (%s) : réglage global seulement" % e]
    if not isinstance(table, dict):
        return {}, ["objet « choix » absent : réglage global seulement"]
    connus = {i["item"] for i in items}
    avis, choix = [], {}
    for k in sorted(table):
        if k not in connus:
            avis.append("élément inconnu ignoré : %s" % k)
    for i in items:
        v = table.get(i["item"])
        if v is None:
            continue
        if v in ("v1", "v2"):
            choix[i["item"]] = v
        else:
            avis.append("%s : valeur %r ignorée (attendu null, v1 ou v2)" % (i["item"], v))
    return choix, avis

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--review", default="audio-review")
    ap.add_argument("--app", required=True)
    a = ap.parse_args()
    dest = os.path.join(a.app, "Contents", "Resources", "elevenlabs")
    items, erreurs = charger_mapping(a.review)
    if erreurs:
        print("ElevenLabs : IMPOSSIBLE de copier :")
        for e in erreurs:
            print("  - " + e)
        if os.path.isdir(dest):
            shutil.rmtree(dest)
        return 2
    manquants = []
    for i in items:
        for v in ("v1", "v2"):
            src = os.path.join(a.review, i["scene"], "%s_%s.mp3" % (i["item"], v))
            if not os.path.exists(src):
                manquants.append(src)
    if manquants:
        print("ElevenLabs : fichiers manquants, rien copié :")
        for e in manquants:
            print("  - " + e)
        if os.path.isdir(dest):
            shutil.rmtree(dest)
        return 2
    durs = {}
    anal = os.path.join(a.review, "analyse-audio.json")
    if os.path.exists(anal):
        try:
            for row in json.load(open(anal, encoding="utf-8")):
                durs[(row["item"], row["version"])] = row.get("dur")
        except Exception:
            pass
    choix, avis = lire_choix(a.review, items)
    if os.path.isdir(dest):
        shutil.rmtree(dest)
    os.makedirs(os.path.join(dest, "v1"))
    os.makedirs(os.path.join(dest, "v2"))
    man = {"complet": True, "deux_versions": True, "defaut": "v1", "items": {}}
    for i in items:
        for v in ("v1", "v2"):
            src = os.path.join(a.review, i["scene"], "%s_%s.mp3" % (i["item"], v))
            fn = "%s/%s.mp3" % (v, i["item"])
            shutil.copyfile(src, os.path.join(dest, fn))
        ent = {
            "fichier_v1": "v1/%s.mp3" % i["item"],
            "fichier_v2": "v2/%s.mp3" % i["item"],
            "systeme": i["systeme"],
            "cle": i["cle"],
            "boucle": bool(i.get("boucle")),
        }
        if (i["item"], "v1") in durs:
            ent["duree_v1"] = durs[(i["item"], "v1")]
        if (i["item"], "v2") in durs:
            ent["duree_v2"] = durs[(i["item"], "v2")]
        if i["item"] in choix:
            ent["choix"] = choix[i["item"]]
        man["items"][i["item"]] = ent
    json.dump(man, open(os.path.join(dest, "manifest.json"), "w"), ensure_ascii=False, indent=1)
    shutil.copyfile(os.path.join(a.review, "mapping-integration.json"),
                    os.path.join(dest, "mapping-integration.json"))
    src_choix = os.path.join(a.review, "choix.json")
    if os.path.exists(src_choix):
        shutil.copyfile(src_choix, os.path.join(dest, "choix.json"))
    print("ElevenLabs : 120 fichiers (v1+v2, %d éléments) copiés dans %s" % (len(items), dest))
    print("ElevenLabs : défaut v1 ; TG_SONS_VERSION=v2|mix pour changer sans recompiler")
    if choix:
        print("ElevenLabs : %d choix élément par élément dans choix.json (les autres suivent le réglage global)" % len(choix))
    else:
        print("ElevenLabs : choix.json sans choix élément par élément (réglage global)")
    for av in avis:
        print("ElevenLabs : avis : " + av)
    return 0

if __name__ == "__main__":
    sys.exit(main())
