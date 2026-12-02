#!/usr/bin/env python3
"""Tests du script de copie ElevenLabs (dossiers temporaires, plus une copie réelle en fin de course)."""
import json, os, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
SCRIPT = os.path.join(ROOT, "tools-gilligan", "elevenlabs-integrer.py")
REAL = os.path.join(ROOT, "audio-review")
ok = fail = 0
def check(c, msg):
    global ok, fail
    print(("  OK     " if c else "  ÉCHEC  ") + msg); ok += c; fail += (not c)
mp = json.load(open(os.path.join(REAL, "mapping-integration.json"), encoding="utf-8"))
items = mp["items"]
check(len(items) == 60, "correspondance : 60 éléments (%d)" % len(items))
check(len({i["item"] for i in items}) == 60, "correspondance : noms uniques")
check(all(i["systeme"] in ("TgSfxEvent", "GagAudioEvent", "GilliganSounds", "MusiqueScene") for i in items), "correspondance : systèmes connus")
check(all(os.path.exists(os.path.join(REAL, i["scene"], "%s_v%d.mp3" % (i["item"], k))) for i in items for k in (1, 2)), "les 120 fichiers v1/v2 existent")
real_choix = json.load(open(os.path.join(REAL, "choix.json"), encoding="utf-8"))
check(set(real_choix["choix"]) == {i["item"] for i in items}, "choix.json réel : un champ par élément")
TEMPS = []
def run(table, review_is_real=False):
    t = tempfile.mkdtemp(); TEMPS.append(t)
    app = os.path.join(t, "X.app")
    os.makedirs(os.path.join(app, "Contents", "Resources", "elevenlabs"))
    open(os.path.join(app, "Contents", "Resources", "elevenlabs", "vieux.mp3"), "w").write("x")
    if review_is_real:
        rv = REAL
    else:
        rv = os.path.join(t, "audio-review")
        os.makedirs(rv)
        shutil.copy(os.path.join(REAL, "mapping-integration.json"), rv)
        anal = os.path.join(REAL, "analyse-audio.json")
        if os.path.exists(anal):
            shutil.copy(anal, rv)
        for i in items:
            os.makedirs(os.path.join(rv, i["scene"]), exist_ok=True)
            for k in (1, 2):
                open(os.path.join(rv, i["scene"], "%s_v%d.mp3" % (i["item"], k)), "w").write("%s v%d" % (i["item"], k))
        if table is not None:
            json.dump({"choix": table}, open(os.path.join(rv, "choix.json"), "w"))
    p = subprocess.run([sys.executable, SCRIPT, "--review", rv, "--app", app], capture_output=True, text=True)
    return p, os.path.join(app, "Contents", "Resources", "elevenlabs"), t

# tout à null : maintenant on copie quand même les 120 fichiers
p, d, t = run({i["item"]: None for i in items})
man = json.load(open(os.path.join(d, "manifest.json"))) if os.path.exists(os.path.join(d, "manifest.json")) else {}
check(p.returncode == 0 and man.get("complet") is True and man.get("deux_versions") is True, "tout à null : copie active, manifeste complet")
check(os.path.exists(os.path.join(d, "v1", items[0]["item"] + ".mp3")) and os.path.exists(os.path.join(d, "v2", items[0]["item"] + ".mp3")), "v1 et v2 présents même sans choix")
check(not os.path.exists(os.path.join(d, "vieux.mp3")), "ancien dossier remplacé (pas de reste)")
nmp3 = sum(1 for root, _, files in os.walk(d) for f in files if f.endswith(".mp3"))
check(nmp3 == 120, "120 MP3 copiés (%d)" % nmp3)

half = {i["item"]: ("v1" if n < 59 else None) for n, i in enumerate(items)}
p, d, t = run(half)
man = json.load(open(os.path.join(d, "manifest.json"))) if os.path.exists(os.path.join(d, "manifest.json")) else {}
check(p.returncode == 0 and man.get("complet") is True, "59/60 choix : copie quand même (120 fichiers)")
check(man.get("items", {}).get(items[0]["item"], {}).get("choix") == "v1", "le choix partiel est inscrit dans le manifeste")

p, d, t = run(None)
check(p.returncode == 0 and os.path.exists(os.path.join(d, "manifest.json")), "choix.json absent : copie quand même (réglage global)")

bad = {i["item"]: "v1" for i in items}; bad[items[3]["item"]] = "v3"
p, d, t = run(bad)
check(p.returncode == 0 and os.path.exists(os.path.join(d, "manifest.json")) and "v3" in p.stdout, "valeur invalide « v3 » : avis, copie conservée")

unk = {i["item"]: "v2" for i in items}; unk["inconnu"] = "v1"
p, d, t = run(unk)
check(p.returncode == 0 and os.path.exists(os.path.join(d, "manifest.json")), "élément inconnu : avis, copie conservée")

# fichier manquant → refus
tmiss = tempfile.mkdtemp(); TEMPS.append(tmiss)
rv = os.path.join(tmiss, "audio-review"); app = os.path.join(tmiss, "X.app")
os.makedirs(rv); shutil.copy(os.path.join(REAL, "mapping-integration.json"), rv)
for i in items:
    os.makedirs(os.path.join(rv, i["scene"]), exist_ok=True)
    for k in (1, 2):
        if not (i is items[0] and k == 2):
            open(os.path.join(rv, i["scene"], "%s_v%d.mp3" % (i["item"], k)), "w").write("x")
p = subprocess.run([sys.executable, SCRIPT, "--review", rv, "--app", app], capture_output=True, text=True)
check(p.returncode == 2 and not os.path.isdir(os.path.join(app, "Contents", "Resources", "elevenlabs")), "v2 manquant : refus, rien copié")

# copie réelle pour les tests de décodage Swift
real_app = tempfile.mkdtemp(); TEMPS.append(real_app)
app_r = os.path.join(real_app, "X.app")
p = subprocess.run([sys.executable, SCRIPT, "--review", REAL, "--app", app_r], capture_output=True, text=True)
dreal = os.path.join(app_r, "Contents", "Resources")
man = {}
mpath = os.path.join(dreal, "elevenlabs", "manifest.json")
if os.path.exists(mpath):
    man = json.load(open(mpath))
check(p.returncode == 0 and man.get("complet") is True and len(man.get("items", {})) == 60, "copie réelle : manifeste 60 éléments")
nmp3 = sum(1 for root, _, files in os.walk(os.path.join(dreal, "elevenlabs")) for f in files if f.endswith(".mp3"))
check(nmp3 == 120, "copie réelle : 120 MP3 (%d)" % nmp3)

# bundle dummy pour les tests d'URL (dernier run dummy encore dans TEMPS — on en recrée un propre)
p, d, t = run({i["item"]: None for i in items})
print("BUNDLE_TEST=" + os.path.dirname(d))
print("BUNDLE_TEST_REAL=" + dreal)
print("RÉSULTAT : %d OK, %d ÉCHEC" % (ok, fail))
# ne pas supprimer BUNDLE_TEST ni BUNDLE_TEST_REAL ; le script de build le fera
keep = {os.path.dirname(d), dreal, t, real_app}
for x in TEMPS:
    if x not in keep and not any(os.path.commonpath([x, k]) == x for k in keep if os.path.exists(k)):
        shutil.rmtree(x, ignore_errors=True)
sys.exit(1 if fail else 0)
