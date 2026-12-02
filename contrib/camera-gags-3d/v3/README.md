# CameraGags3DGilligan v3 : profondeur de la scène

La v3 corrige les deux limites connues de la v2 en donnant aux gags 3D un accès **en lecture seule** à la profondeur de la scène
de l'app (`GlobeRenderer.depth`, `depth32Float`).

1. **Réfraction selon la profondeur.** En v2, tout ce qui se trouve derrière la vitre était supposé loin : un objet collé à la
   vitre (le rocher, le pigeon écrasé) était décalé autant que l'horizon. En v3, un point à la distance Z derrière une vitre placée
   à g = 0,30 m est vu décalé de **k = 1 − g/Z** fois le décalage « lointain ». Z vaut le minimum entre la profondeur des objets des
   gags et celle de la scène. On la lit **au pixel** puis **à l'échantillon réfracté** (première estimation), et on garde le plus
   petit k. Ce masque, avec le rejet de l'échantillon, fait qu'un objet proche n'est ni décalé ni « tiré » dans l'image réfractée
   d'un fond lointain voisin. Le fond lointain (mer, île, ciel, avec k ≈ 1) garde la réfraction de la v2.
2. **Soft particles près de la géométrie de la scène.** Les sprites s'estompent quand ils approchent de l'île, du décor ou des
   personnages : alpha × smoothstep((Z_scène − z_sprite) / (0,15 · z_sprite)). Le fondu v2 près des objets des gags est conservé.
   Un sprite situé derrière la géométrie disparaît.

**Repli :** sans profondeur (`sceneDepth: nil`), ou avec une profondeur inutilisable, le résultat est **identique octet pour octet à
la v2**. C'est testé sur 16 gags × 3 modes, contre une copie de la v2 compilée à côté.

## Fichiers

| Chemin | Rôle |
|---|---|
| `Sources/CameraGags3DGilligan/` | le module v3, avec les 8 mêmes fichiers que dans l'app. Changés : `G3DRenderer`, `G3DShaders`, `G3DOffscreen` |
| `Sources/CameraGags3DV2Ref/` | copie intégrale de la v2, pour le test d'équivalence |
| `Sources/CameraGags2DRef/`, `G3DHarnessUtil/` | référence 2D (horaire) et outils du banc (percentiles, planches, journal, accessoires d'aperçu v3) |
| `Sources/g3d-bench/` | banc v3 : coût GPU **sans / avec** profondeur |
| `Sources/g3d-tools/` | `sons`, `captures` (v2), `captures-v3` (avant/après), `sonde` |
| `Tests/CameraGags3DTests/` | tests v1 + v2 + **v3** (`V3Tests.swift`, `V2RefRender.swift`) |
| `shaders/CameraGags3D.metal` | copie lisible du source Metal (compilé à l'exécution, l'outil `metal` est absent) |
| `integration.patch` | **substitution du patch v2** (arbre actuel → v3) ; voir `INTEGRATION.md` |
| `integration-sur-v2.patch` | variante **par-dessus** le patch v2 |
| `integration-build-gilligan.patch` | optionnel : tests v3 dans `build-gilligan.sh` |
| `_bench/bench.csv`, `_bench/BENCH.md` | mesures du banc |
| `_preview/planche_avant_apres_v3.png`, `planche_zooms_v3.png`, `planche_contact_v3.png` | captures avant (v2) / après (v3), zooms, planche des 16 gags |
| `_tools/*.command` | scripts lancés dans des fenêtres Terminal visibles (journaux dans `_logs/`) |
| `_tools/edit_*_v3.py`, `make_patch_v3.py` | modifications exactes appliquées aux sources v2, et fabrication des patchs |

## API ajoutée (compatible : tous les nouveaux paramètres ont une valeur par défaut)

```swift
let sd = G3DSceneDepth(texture: renderer.sceneDepth!, near: f.near, far: f.far, metersPerUnit: 1)
try gags.encode(commandBuffer: cb, target: drawable.texture, sceneColor: nil, t: lensTime,
                view: view, lighting: li, sceneDepth: sd)          // sceneDepth: nil → v2 exact
gags.lastStats.sceneDepth            // .none / .used / .sizeMismatch / .notShaderRead / .unsupportedFormat / .invalidRange
gags.lastStats.depthAwareRefraction  // vrai si la vitre a été réfractée selon la profondeur sur cette passe
gags.depthAwareRefraction = true     // réglage (défaut true)
gags.sceneSoftRange = 0.15           // portée relative du fondu « scène »
```

Exigences sur la texture : `depth32Float` (ou `depth16Unorm` / `depth32Float_stencil8`), usage `.shaderRead`, même taille que la
cible, et contenu **conservé** (`storeAction = .store`) par la passe qui l'écrit, dans le même command buffer avant les gags.
Projection perspective Metal standard [0, 1], non inversée.

## Chiffres (mesurés sur ce Mac, Apple M5 Max, hors écran, 26 nov. 2026)

Coût GPU de la passe des gags, en moyenne sur 12 s simulées par gag (720 images), passe sérialisée :

| résolution | gags où la vitre est visible (12) : sans → avec | surcoût | pire gag | gags sans vitre (4) |
|---|---|---:|---:|---:|
| 1920×1080 | 0,298 → 0,310 ms | **+0,012 ms (+3,9 %)** | +0,018 ms (raclette) | +0,000 ms |
| 3456×2234 | 1,044 → 1,132 ms | **+0,088 ms (+8,4 %)** | +0,174 ms (plumes) | +0,000 ms |

Débit hors écran sans vsync (1re passe, 3 images en vol), moyenne des 16 gags : 1080p 8420 i/s sans, 8532 avec ; Retina 2612 i/s
sans, 2542 avec. Pire p99 du temps d'image : 1080p 0,709 / 0,740 ms ; Retina 2,126 / 2,220 ms. Aucune erreur GPU sur 46 080 images.
Ce débit ne correspond pas à l'affichage à 60 Hz du jeu (le jeu n'a pas été lancé). Le détail par gag est dans `_bench/BENCH.md`.

Effet mesuré par les tests (écart moyen au rendu « non décalé », en somme |ΔRVB| sur 0…765) : rocher à 0,31–0,37 m derrière les
craques, **50,74 en v2 → 13,25 en v3** ; pigeon plaqué sur la vitre, **54,09 → 7,64**. Pour le fond lointain, l'écart v3/v2 est de
0,036 et 0,141, contre un effet de réfraction de 0,50 et 1,69 (la réfraction est conservée). Fondu des traits de vitesse selon la
distance du mur : 0 (mur à 2 m ou 0,6 m) → 0,0046 → 0,0219 → 0,0421 → 0,0623 → 0,0659 (mur à 0,31 m), en luminance retirée par pixel.

## Limites restantes

- La profondeur de la scène n'existe qu'au pixel près. Une arête très fine (un brin d'herbe) peut donner un k « tout ou rien »
  sur un ou deux pixels.
- Le décor d'aperçu ne fait que tenir lieu de l'île : la mesure dans le jeu réel reste à faire après intégration. Le journal
  `perf` de `GlobeScene` donne le temps GPU par phase.
- La bouffée de sable du gag `sable` est déjà cachée par le talus opaque des gags, en v2 comme en v3. Le fondu « scène » ne s'y voit
  donc que si l'île est plus proche que le talus.
- Les maillages des gags ne sont pas occultés par la scène : par conception, ils sont sur l'objectif, donc devant tout.

## Lancer (fenêtres Terminal visibles, tout reste dans `v3/_tmp/`)

`_tools/03_tests.command` (tests), `_tools/04_captures.command`, `_tools/05_bench.command` et `_tools/06_patch_check.command`
(patchs, dry-run, build release d'une copie de l'app).
