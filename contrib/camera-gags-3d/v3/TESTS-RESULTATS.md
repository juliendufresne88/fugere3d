# Résultats des tests — CameraGags3DGilligan v3

Lancés par `_tools/03_tests.command` dans une fenêtre Terminal visible, le **26 nov. 2026 à 14 h 39 (heure de Toronto)**, sur Apple M5 Max.
`swift test` avec `--enable-swift-testing` et `-F`/`-rpath` vers `Testing.framework`, comme pour la v1 et la v2. Le build et les caches
sont dans `v3/_tmp/`. Journal brut : `TESTS-RESULTATS-brut.log` (copie de `_logs/tests-brut.log`).

```
✔ Test run with 32 tests in 3 suites passed after 6.209 seconds.
```

Ce total compte **32 tests**, dont 3 paramétrés de 16 cas chacun : 14 tests v1, 9 tests v2 et **9 tests v3**. Aucun échec. Le code de
sortie de `swift test` est 0.

## Tests v3 (`Tests/CameraGags3DTests/V3Tests.swift`)

| Test | Ce qui est vérifié | Mesure réelle |
|---|---|---|
| sans profondeur = v2 | 16 gags × 3 modes (full / cracks / off) à 640×360 : image v3 avec `sceneDepth: nil` **identique octet pour octet** à celle du module v2 compilé à côté (`CameraGags3DV2Ref`) | 48/48 identiques |
| profondeur inutilisable | taille ≠ cible, sans `.shaderRead`, format `r32Float`, near > far → statut `sizeMismatch` / `notShaderRead` / `unsupportedFormat` / `invalidRange`, chemin v2, image identique | 4/4 |
| linéarisation | murs à 0,31 / 0,5 / 3 / 12 m écrits par le shader, relus sur le CPU par `viewDepthMeters` | écart < 0,2 % |
| **objet proche non décalé** | rocher de la scène à 0,31–0,37 m derrière les craques (t = 4,5 s) : écart moyen au rendu « non décalé » (même vitre, IOR ≈ 1) dans le disque du rocher | v2 **50,74** → v3 **13,25** (seuil : v3 < 30 % de la v2) |
| objet des gags non décalé | pigeon plaqué sur la vitre (t = 1,6 s), disque de 40 px autour de l'impact | v2 **54,09** → v3 **7,64** |
| fond lointain | mer, île et ciel : la réfraction v2 est conservée | t = 4,5 s : effet 0,502, écart v3/v2 0,036 ; t = 6,4 s : effet 1,689, écart 0,141 |
| **fondu près de la géométrie** | mur de la scène juste derrière les sprites, puis à 5 m | étincelles (mur à 0,318 m) 1,069 ; vitesse (0,36 m) 0,042 ; tambours (0,40 m) 0,150 ; mur à 5 m : 0,000 pour les trois (luminance retirée par pixel). Soft coupées : la profondeur ne change rien (image identique) |
| fondu progressif | traits de vitesse (0,33–0,41 m), mur de 2 m à 0,31 m | 0 / 0 / 0,0046 / 0,0219 / 0,0421 / 0,0623 / 0,0659, monotone |
| chemins | réfraction selon la profondeur seulement en `.full` avec la vitre visible ; profondeur quand même utilisée sans la vitre (sprites) ; `.cracks` sans réfraction selon la profondeur ; 16 gags avec rocher : aucune erreur GPU | conforme |

Les tests v1 et v2 (horaire identique au 2D, projection, réfraction v2, soft particles v2, polissage, sons, banc, optimisation des
craques) passent sans changement sur le module v3.

## Patch (`_tools/06_patch_check.command`, journal `_logs/06_patch_check.log`)

Exécution finale du **26 nov. 2026 de 14 h 45 à 14 h 46 (heure de Toronto)**, sur l'arbre actuel :

| Étape | Code |
|---|---|
| `make_patch_v3.py` (lit l'arbre actuel, écrit dans `v3/_tmp/patch-v3-144518/` puis dans `v3/`) | 0 |
| `patch --dry-run` de `integration.patch` sur l'arbre **réel** (aucune écriture) | **0** |
| `patch --dry-run` de `integration-build-gilligan.patch` sur l'arbre réel | 0 |
| `patch --dry-run` du patch v2 sur l'arbre réel (rappel) | 0 |
| application de `integration.patch` sur la copie `v3/_tmp/appcheck-144518/` | **0** |
| copie `appcheck-surv2-144518` : patch v2, puis `integration-sur-v2.patch` (dry-run, puis application) | 0 / 0 / 0 |
| les deux chemins donnent le même `macos/Sources` (`diff -r`) | **IDENTIQUES** |
| 8 fichiers CameraGags3D de la copie identiques aux sources v3 | 8/8 |
| `swift build -c release --product BlocFugeur3D` de la copie patchée (app **non lancée**) | **0** (`Build of product 'BlocFugeur3D' complete!`, 30,3 s) |
| même build sur un témoin **non patché**, copié au même moment | 0 (28,5 s) |

Incident pendant la vérification (sans lien avec le patch) : à 14 h 37, un autre agent a ajouté
`macos/Sources/BlocFugeur3D/G3DExtraSounds.swift` et modifié `GilliganMode.swift` et `build-gilligan.sh`. Entre 14 h 37 et 14 h 40,
l'arbre **ne compilait plus, même sans patch** : Swift 6 refusait `static var assetsDirectory` (« not concurrency-safe »). L'exécution
de 14 h 40 le montre : erreur identique dans la copie patchée et dans le témoin non patché. Le fichier a été corrigé à 14 h 40 par son
auteur. Le patch v3 ne touche aucun de ces trois fichiers. Le patch `integration-build-gilligan.patch` est régénéré à chaque exécution
à partir du `build-gilligan.sh` actuel. `_tools/07_build_contournement.command` (14 h 43–14 h 44) avait été préparé pour contourner
l'erreur dans une copie, mais le fichier était déjà corrigé. Il n'a donc rien modifié : la ligne visée était absente. Il a donné un
second build release patché à **0**.

Un premier build patché avait aussi réussi à 14 h 32 (code 0), sur l'arbre de 14 h 32. Son journal complet ne contient aucun
avertissement venant des fichiers touchés par le patch : tous ses avertissements viennent d'autres fichiers de l'app.

## Ajout du 26/11, 15:09–15:12 : mesure en jeu et planche réfraction

- `mesure-en-jeu/tester.sh` (15:09) : **9/9 tests unittest OK**. Le test du vrai journal en fait partie.
  `mesurer.sh` sur un journal d'EXEMPLE synthétique : OK.
  Le vrai journal `/tmp/tg-gilligan.log` (14:20, 192 lignes, 13 lignes perf) a été lu en lecture seule et reste inchangé
  (md5 63c4cd957bbf767b9ea512c11b3e8a0f, 11252 octets).
- `swift test` (`_tools/03_tests.command`, 15:10) : **✔ Test run with 34 tests in 4 suites passed after 6.233 seconds**.
  Ce sont les 32 tests d'avant plus la suite « Mesure en jeu » (2 tests).
- `_tools/08_mesure_patch_check.command` (15:10–15:11) : `integration-mesure.patch` (58 lignes, 1 fichier).
  Sur une copie déjà patchée v3 : dry-run 0, application 0, résultat identique à l'arbre de référence,
  et **compilation release de la copie : 0** (57,3 s, rien n'est lancé).
  Le dry-run sur l'arbre actuel sans v3 donne aussi 0.
- `g3d-tools planche-julien` (15:09) : `_preview/planche_refraction_pour_julien.png`, **2960×3839 px**,
  7 moments × 4 vues (AVANT : `cracks`, profondeur `none` ; APRÈS : `full`, profondeur `used`, réfraction selon la profondeur),
  chemins relus dans `lastStats`.

## Correctif durée lentille (26/11, 15:26–15:33)

- `correctif-duree-lentille.patch` : 51 lignes, md5 `5d1ec4cad39b9f1ef289d674bb836049`, 2 fichiers
  (ajout de `Globe/LensWindow.swift`, 1 ligne remplacée dans `Globe/GilliganStory.swift`). Option et calendrier : `CORRECTIF-DUREE-LENTILLE.md`.
- `_tools/09_correctif_check.command` (15:31–15:32, journal `_logs/09_correctif_check.log`), copies dans `_tmp/correctif-153121/` :
  integration.patch v3 sur les 3 copies : 0 ; dry-run du correctif sur l'arbre actuel + v3 : 0 ; application : 0 ;
  résultat identique à la référence ; dry-run en lecture seule sur l'arbre réel sans v3 : 0 ;
  `integration-mesure.patch` toujours applicable après le correctif : 0 ; **compilation release de la copie : 0** (54,7 s, rien n'est lancé).
- `swift test` (15:33) : **« Test run with 41 tests in 5 suites passed »**, dont la suite « Correctif durée lentille » (7 tests).
  Le premier essai, à 15:32, avait échoué à la compilation (`#require` imbriqué) ; c'est corrigé par `_tools/fix_require.py`.
- `mesure-en-jeu/tester.sh` (15:30) : 10 tests unittest OK (dont `test_correctif_duree_lentille`), `mesurer.sh` OK de bout en bout,
  vrai journal inchangé.
