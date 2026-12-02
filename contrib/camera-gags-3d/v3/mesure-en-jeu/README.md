# Mesure en jeu des gags 3D (v3)

Ce dossier mesure les FPS et le temps GPU **par gag** et **par phase** à partir du journal que le jeu écrit déjà.
Il **ne lance pas le jeu**, ne tue aucun processus, n'utilise pas sudo et ne lit le journal qu'en **lecture seule**.

## Commande exacte, après l'intégration et une partie

```bash
cd ~/TetrisGilligan/contrib/camera-gags-3d/v3/mesure-en-jeu
./mesurer.sh --passe derniere --etiquette "v3, profondeur prêtée"
```

Les résultats vont dans `mesure-en-jeu/resultats/<date-heure>/` : `MESURE.md`, `gags.csv` et `phases.csv`.
Options : `--journal <fichier>` (par défaut `/tmp/tg-gilligan.log`), `--sortie <dossier>`, `--passe toutes|derniere|<n>`.

Pour comparer v2 et v3 dans le jeu, faire deux parties et lancer `./mesurer.sh --passe derniere` après chacune :
une partie avec `TG_GAGS3D_PROFONDEUR=0` (chemin v2), une partie sans cette variable (v3). Les repères
« gags 3D : profondeur de la scène … » du journal sont recopiés dans `MESURE.md` pour chaque passe.

## Le journal : où il est écrit, son format, comment l'activer

- `tgLog` (`macos/Sources/BlocFugeur3D/GilliganMode.swift`, ligne 9) ajoute chaque message à **`/tmp/tg-gilligan.log`**,
  précédé de `CACurrentMediaTime()` (secondes, 3 décimales). Le fichier est créé s'il manque.
- `GlobePerf` (`macos/Sources/BlocFugeur3D/Globe/GlobeScene.swift`) est **toujours actif**, sans variable à régler.
  À chaque changement de phase du globe, il écrit une ligne d'agrégats pour la phase qui se termine :
  `perf <phase> (<l>×<h>) : <i/s> i/s moy, pire image <ms> ms, <n> images > 20 ms sur <N>, GPU moy <ms> ms max <ms> ms, triangles personnages max <n>`.
  La première image de chaque phase n'est pas comptée. Le temps d'image est l'intervalle CPU entre deux appels à `perf.frame`.
  Le temps GPU vaut `gpuEndTime − gpuStartTime` du command buffer.
- Les 16 gags se jouent tous pendant la phase **`vol-stationnaire-gags`** (temps d'histoire 10 à 20 s, temps lentille 0 à 10 s,
  `StoryTimeline` `lensStart = 10`, `lensEnd = 20`). **Le journal de base ne donne donc qu'une ligne pour l'ensemble des gags.**
  Par gag, `mesurer.sh` recopie alors les agrégats de cette phase (moyenne, pire image, GPU moyen et max), sans p1 ni p99,
  et le signale dans la colonne `source`.
- **Pour avoir les vrais p1 et p99 par gag**, deux choses sont nécessaires :
  1. appliquer, après `integration.patch`, le petit patch optionnel `integration-mesure.patch`
     (`patch -p1 -d ~/TetrisGilligan < integration-mesure.patch`, 1 fichier, GlobeScene.swift) ;
  2. lancer le jeu avec **`TG_PERF_IMAGES=1`** dans l'environnement, par exemple
     `open --env TG_PERF_IMAGES=1 <l'app>`, ou `TG_PERF_IMAGES=1 <commande de lancement habituelle>`.

  Le jeu écrit alors une ligne `perfimg phase=… k=… t=… dt_ms=… gpu_ms=… lentille=… histoire=…` pour chaque image,
  **en un seul bloc au changement de phase** : il n'y a aucune écriture disque par image.
  `mesurer.sh` les utilise automatiquement. Sans la variable, le comportement reste exactement celui d'avant.
  Le patch a été vérifié sur des copies dans `v3/_tmp/mesurecheck-*` : dry-run, application et compilation release,
  sans rien lancer. Le détail est dans `_tools/08_mesure_patch_check.command`.

## Gags absents du jeu

En jeu, le temps lentille s'arrête à 10 s. Les gags `tambours` (20 s), `ailes`, `sable` et `noir` commencent après :
**ils ne sont jamais joués dans la partie**, et `mesurer.sh` les marque « hors jeu ». Les fenêtres des 16 gags sont dans
`fenetres_gags.json`, qui est une copie de `G3DGag.span`. Le test swift-testing « fenêtres de mesure = G3DGag.span » vérifie qu'elles sont identiques.

Avec `correctif-duree-lentille.patch` (voir `../CORRECTIF-DUREE-LENTILLE.md`), ces 4 gags sont joués. Mesurer alors avec
`./mesurer.sh --fenetres fenetres_gags-correctif.json` : cette variante décrit les 4 fenêtres jouables et le moment de
l'histoire de chaque gag. Un gag joué sur plusieurs fenêtres a une phase du type `orbite-radeau+coup-de-fesses`.

## Tests

- `./tester.sh` : 10 tests unittest (dont 1 pour la variante correctif) du parseur, sur des journaux d'**EXEMPLE** générés par `gen_exemple.py`.
  Les données y sont synthétiques et étiquetées comme telles dans le journal et dans `MESURE.md`.
  Le script teste aussi `mesurer.sh` de bout en bout, puis le **vrai journal** `/tmp/tg-gilligan.log` s'il existe, en lecture seule
  (md5, taille et date sont comparés avant et après). Les fichiers temporaires vont dans `v3/_tmp/mesure-tests/`.
- `swift test` (via `_tools/03_tests.command`) : suite « Mesure en jeu » (fenêtres = `G3DGag.span`, et lancement de `test_mesure.py`).

## Fichiers

| fichier | rôle |
|---|---|
| `mesurer.sh` | point d'entrée (bash) |
| `mesure.py` | parseur, Python 3.9+, bibliothèque standard seulement |
| `fenetres_gags.json` | fenêtres des 16 gags (temps lentille) et fenêtre lentille du jeu |
| `fenetres_gags-correctif.json` | variante pour un jeu avec `correctif-duree-lentille.patch` (4 fenêtres jouables) |
| `integration-mesure.patch` | instrumentation optionnelle par image (`TG_PERF_IMAGES=1`) |
| `gen_exemple.py` | générateur de journal d'EXEMPLE (synthétique) pour les tests |
| `test_mesure.py`, `tester.sh` | tests |
| `exemples-de-sortie/` | une sortie sur l'EXEMPLE synthétique, et une sur le vrai journal du 26/11 à 14:20 (lu en lecture seule, agrégats seulement) |
