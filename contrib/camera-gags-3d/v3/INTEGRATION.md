# Intégration de CameraGags3DGilligan v3 dans l'app (à faire par Master-Bait)

Rien n'a été modifié dans `~/TetrisGilligan/macos/`. Les patchs sont prêts et vérifiés (section 5).

## 1. Quel patch ? (n'en appliquer qu'UN)

| Situation de `macos/` | Patch à appliquer |
|---|---|
| Le patch v2 **n'est pas** appliqué (cas d'aujourd'hui) | **`integration.patch`**. Il **remplace** le patch v2 : il apporte d'un coup tout le contenu v2 (réfraction, soft particles, polissage, sons coupés par défaut, `framebufferOnly = false`) et la v3. |
| Le patch v2 **est déjà** appliqué | **`integration-sur-v2.patch`**. Il s'applique **par-dessus** la v2 et n'apporte que les changements v3. |

Les deux chemins donnent **exactement le même arbre**. La vérification a été faite par `diff -r` sur les deux copies : « IDENTIQUES ».
Il ne faut pas appliquer `integration.patch` sur un arbre déjà patché en v2 : il échouerait (hunks déjà présents).

```bash
cd ~/TetrisGilligan
# cas d'aujourd'hui (v2 non appliqué) :
patch --dry-run -p1 < contrib/camera-gags-3d/v3/integration.patch     # vérification, aucune écriture
patch -p1 < contrib/camera-gags-3d/v3/integration.patch
# OU, si le patch v2 a déjà été appliqué :
patch --dry-run -p1 < contrib/camera-gags-3d/v3/integration-sur-v2.patch
patch -p1 < contrib/camera-gags-3d/v3/integration-sur-v2.patch
```

Optionnel : `integration-build-gilligan.patch` fait tourner les tests **v3** (`contrib/camera-gags-3d/v3`) au lieu de ceux de la v1
(`_harness`) dans `build-gilligan.sh`. Il est fait contre le `build-gilligan.sh` actuel. Il **remplace** le patch build-gilligan de
la v2 : il ne faut appliquer que l'un des deux.

## 2. Contenu

`integration.patch` modifie 8 fichiers (855 lignes ajoutées, 74 retirées) :

| Fichier | Changement |
|---|---|
| `…/CameraGags3D/G3DRenderer.swift` | v2, plus v3 : `G3DSceneDepth` (texture, near, far, mètres par unité), paramètre `sceneDepth:` (défaut `nil`) sur les deux `encode`, `G3DSceneDepthStatus` (validation : format, `.shaderRead`, taille, near/far), `G3DPassStats.sceneDepth` / `.depthAwareRefraction`, profondeur de vue des gags **conservée** (`.store`, private) seulement quand la réfraction dépend de la profondeur, textures factices sinon, `depthAwareRefraction` et `sceneSoftRange` (0,15) réglables |
| `…/CameraGags3D/G3DShaders.swift` | v2, plus v3 : `g3dSceneZ` (linéarisation de la profondeur), vitre (k = 1 − g/Z au pixel et à l'échantillon, garder le plus petit), sprites (fondu près de la géométrie de la scène), décor d'aperçu avec profondeur (tests et banc seulement) |
| `…/CameraGags3D/G3DOffscreen.swift` | v2 (`lastGPUTime`), plus v3 : décor d'aperçu avec profondeur (`props:`, `giveDepth:`), utilisé seulement par les tests et le banc |
| `…/CameraGags3D/G3DScene.swift`, `G3DSounds.swift` (nouveau) | v2 sans changement (polissage, sons) |
| `…/Globe/GlobeRenderer.swift` | **v3** : `var keepDepthForGags = false`, `var sceneDepth: MTLTexture? { depth }`, et `storeAction` de la profondeur : `f.story != nil && (storyFX != nil \|\| keepDepthForGags) ? .store : .dontCare` |
| `…/Globe/GlobeScene.swift` | v2 (sons `TG_GAGS3D_SONS=1`, journal du chemin de réfraction), plus v3 : `renderer.keepDepthForGags = true`, profondeur passée aux gags **dans l'île seulement** (`G3DSceneDepth(texture: renderer.sceneDepth, near: f.near, far: f.far, metersPerUnit: 1)`), et un journal unique `gags 3D : profondeur de la scène = used`. `TG_GAGS3D_PROFONDEUR=0` donne le comportement v2 exact. |
| `…/Globe/GlobeView.swift` | v2 : `framebufferOnly = false` |

`integration-sur-v2.patch` touche 5 fichiers (292 lignes ajoutées, 15 retirées) : `G3DRenderer`, `G3DShaders`, `G3DOffscreen`,
`GlobeRenderer` et `GlobeScene`.

## 3. Ce que j'ai relu dans l'arbre ACTUEL (lecture seule, 26 nov. 2026 vers 14 h 20, heure de Toronto)

L'arbre contient maintenant les feuilles, les ombres de feuilles, la végétation au vent et l'éclairage ECL.

- **Texture** : `GlobeRenderer.depth`, créée par `ensureTargets(w, h)` à la **taille de la cible**, au format `depthFormat = .depth32Float`,
  avec `usage = [.renderTarget, .shaderRead]` et `storageMode = .private`. Elle est **déjà lisible en shader**, il n'y a rien à changer
  côté texture. Le G3D la lit avec `depth2d<float>.read()` et ne l'attache **jamais** comme cible : elle reste en lecture seule.
- **`storeAction` de la profondeur dans la passe « GlobeScene »** : `f.story != nil && storyFX != nil ? .store : .dontCare`. Sans le
  module de particules, la profondeur n'est donc pas conservée. Le patch ajoute `|| keepDepthForGags`. Dans le jeu, avec les particules
  actives, c'était déjà `.store` : **aucun coût de bande passante en plus**.
- **`depthStencilPixelFormat`** : `GlobeView` est à `.invalid`, tout comme la vue de `App.swift`. Les MTKView n'ont pas de profondeur
  à elles. La seule profondeur de la scène est celle du GlobeRenderer, ce qui ne change rien. (`EngloutissementView`, la vue autonome
  du banc de particules, a `.depth32Float`, mais elle n'est pas utilisée par la scène de l'île.)
- **Qui écrit la profondeur (île)** : le terrain (`dsWrite`), le décor et les prototypes (`pMesh`), **la végétation au vent**
  (`vent.dessiner` : pipelines en `.depth32Float`, état `dsWrite` hérité), les personnages opaques, les cocotiers, **les feuilles qui
  tombent** (`FeuFeuilles.encodeDraw` : `dsLeaves`, `.less` + écriture, dans le même encodeur) et l'océan (`dsWrite` encore actif).
  La chute d'eau, la brume et les personnages translucides la lisent seulement (`dsRead`).
- **Ombres des feuilles** (`FeuillesOmbres`) et ombres du soleil (`EclairageGPU`) : elles écrivent dans la **carte d'ombre** `ecl.carte`,
  qui est une autre texture. La profondeur de la scène n'est pas touchée.
- **Autres lecteurs** : `EngloutissementFX.draw` lit la même profondeur en texture (`.shaderRead`), après la passe scène. Le G3D la lit
  ensuite dans le même command buffer. Ce ne sont que des lectures, sans conflit. L'ordre est garanti par le suivi des dépendances
  de Metal (texture private, `hazardTrackingMode` par défaut).
- **Projection** : `gPerspective(fovY, aspect, near: f.near, far: f.far)` (Metal [0, 1], non inversée) → D = B / (d + A), avec
  A = far/(near−far) et B = far·near/(near−far). Dans l'île, 1 unité = 1 m (terrain de 1600 m), d'où `metersPerUnit = 1`. La vitre
  des gags est à 0,30 m. En mode globe (unité = rayon terrestre), les gags ne tournent pas et la profondeur n'est pas passée.

## 4. Comportement et repli

- `sceneDepth: nil`, ou `TG_GAGS3D_PROFONDEUR=0` : l'image est **identique octet pour octet à la v2**. C'est testé sur les 16 gags et
  les 3 modes de réfraction, contre une copie compilée de la v2.
- Profondeur inutilisable (mauvaise taille, sans `.shaderRead`, mauvais format, near/far invalides) : le G3D l'ignore, garde le chemin v2
  et indique la raison dans `lastStats.sceneDepth` (`sizeMismatch`, `notShaderRead`, `unsupportedFormat`, `invalidRange`).
  Le `GlobeScene` patché la journalise une fois.
- La réfraction selon la profondeur n'est active qu'en mode `.full`, quand la vitre est visible (2ᵉ passe) et que
  `depthAwareRefraction = true`. Les soft particles « scène » sont actives dès que la profondeur est fournie et que
  `softParticles = true`.

## 5. Vérification faite (`_tools/06_patch_check.command`, journal `_logs/06_patch_check.log`)

Voir `TESTS-RESULTATS.md` § « Patch » pour l'heure et les codes exacts : dry-run sur l'arbre réel, application sur des copies dans
`v3/_tmp/appcheck-*`, et build release de l'app copiée (non lancée) à côté d'un **témoin non patché** copié au même moment.

## 6. Coût

Voir `_bench/BENCH.md`. En résumé : +0,012 ms GPU par image à 1080p et +0,088 ms en Retina 3456×2234 sur les 12 gags où la vitre
est visible, et environ 0 sur les autres (Apple M5 Max, hors écran).
