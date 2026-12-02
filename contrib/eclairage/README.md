# Tetris Gilligan · module éclairage et ombres (île et radeau)

Dossier : `~/TetrisGilligan/contrib/eclairage/`. Écrit pour Master-Bait · LaVerge le 26 novembre 2026.
**Rien n'est branché dans l'app** : aucun fichier hors de ce dossier n'a été modifié. C'est Master-Bait qui intègre,
en suivant la section « Intégration » plus bas.

Aucune ressource externe : pas de texture, pas de modèle, rien de téléchargé. Tout est calculé en code
(donc aucune question de licence ; rien à ajouter aux crédits CC0).

## Ce que ça fait

| Effet | Comment |
|---|---|
| **Soleil tropical + ombres portées** | Une shadow map (carte d'ombre) du soleil, 2048 × 2048, qui suit le point visé par la caméra. Les personnages, le radeau-Sam, les palmiers, la cabane, les rochers, la bûche et les maillages de l'histoire (banc de sable, bébé cocotier) projettent leur ombre sur le sable, l'herbe, le radeau, entre eux, et sur l'eau (ombre du radeau). Bords doux (filtre de 8 échantillons × 4 comparaisons matérielles). |
| **Lueur de la lave** | Une lumière ponctuelle orange au-dessus du cratère, qui suit l'île quand elle bascule et s'enfonce. Son intensité suit `fx.lavaGlow` (contrib/particules), avec un léger scintillement plus nerveux pendant le séisme. Elle teinte aussi l'horizon du ciel du côté du volcan et un peu l'eau. |
| **Éclairs** | Une lumière directionnelle bleutée qui vient de la zone des éclairs au-dessus du volcan, d'intensité `fx.flashIntensity` (contrib/particules). Elle éclaire aussi les zones à l'ombre et blanchit un peu le ciel. Une partie du flash reste dans `u.sunDir.w` (facteur `1 + 0,5 × éclair` au lieu de `1 + 1,4 × éclair`) pour l'eau, la chute et la brume, qui ne sont pas modifiées. |
| **Ambiance et ciel** | Lumière d'ambiance en hémisphère (bleu du ciel en haut, sable en bas, comme avant). Pendant l'éruption : soleil voilé de 35 %, ambiance qui tire vers le brun-rouge, ciel qui se mélange à la couleur des cendres et s'assombrit de 30 %. |

Les valeurs `fx.flashIntensity` et `fx.lavaGlow` sont **lues seulement** (contrib/particules n'est pas touché).
Comme avant, elles sont lues au début de l'image, donc avec une image de retard ; ça ne se voit pas.

## Fichiers

| Fichier | Rôle |
|---|---|
| `Sources/EclairageTypes.swift` | Les types : `EclEntrees` (ce que l'app donne), `EclReglages` (tous les réglages, avec un défaut), `EclQualite` (basse, moyenne, haute), `EclEtat` (le résultat) et `EclGPUUniforms` (le bloc envoyé au GPU, 256 octets). |
| `Sources/EclairageModele.swift` | `EclModele.calculer(...)` : calculs purs sur le CPU (soleil, ciel, lave, éclairs, matrice de la shadow map arrondie au texel pour que les ombres ne « nagent » pas). Testable sans GPU. |
| `Sources/EclairageShaders.swift` | `eclMetalPrelude` : les fonctions Metal (`ecl_ombre`, `ecl_eclairer`, `ecl_lave`, `ecl_eclair`, `ecl_ambiance`, `ecl_ciel`) à insérer dans `globeMetalSource`. `eclMetalAutonome` sert aux tests. |
| `Sources/EclairageGPU.swift` | `EclairageGPU` : crée la shadow map, les pipelines « profondeur seule » (faits avec **les vertex shaders de l'app**), encode la passe d'ombre et lie le tout à la passe de scène. |
| `Integration/EclairageApp.swift` | Le pont avec l'app : `EclEntrees(frame:cratere:fx:)` lit `GlobeFrame`, `StoryFrame` et `EngloutissementFX`. Ne compile qu'avec les sources de l'app. |
| `outils/generer_patch.py` | Lit (sans les modifier) `GlobeRenderer.swift` et `GlobeShaders.swift` **actuels** de l'app et produit les copies patchées et les diffs ci-dessous. S'arrête avec un message clair si un endroit à modifier a changé. |
| `apercu-integration/original/` | Copie des deux fichiers de l'app au moment de la dernière vérification (référence du diff). |
| `apercu-integration/patche/` | Les deux mêmes fichiers avec l'éclairage branché. Ce sont eux qui ont servi aux captures « après ». |
| `patches/GlobeRenderer.swift.diff`, `patches/GlobeShaders.swift.diff` | Les changements exacts, au format `diff -u`. |
| `Tests/main.swift` | Tests headless : calculs CPU, taille de `EclU` côté GPU, scène d'essai rendue avec et sans ombres. |
| `Harness/main.swift` | Banc d'essai qui rend la **vraie** scène de l'île (GlobeDirector + GlobeRenderer de l'app) avant et après, et mesure le temps GPU. |
| `verifier.command` | Tout vérifier dans une fenêtre Terminal visible, journal dans `logs/`. |
| `captures/` | Captures avant/après (voir plus bas). |

## Intégration (pour Master-Bait)

Il y a 3 étapes. Le `Package.swift` ne change pas : la cible `BlocFugeur3D` prend tout ce qui est sous `macos/Sources/BlocFugeur3D/`.

**1. Régénérer le patch sur les fichiers actuels** (d'autres bots modifient `GlobeShaders.swift`, par exemple contrib/ecume à 11 h 49) :

```
cd ~/TetrisGilligan/contrib/eclairage
python3 outils/generer_patch.py
```

Si les deux lignes disent `OK`, les copies de `apercu-integration/patche/` sont à jour. S'il y a un `ÉCHEC`, le message montre le bout de code qui n'a pas été retrouvé : il faut alors faire la modification à la main (voir l'étape 3, qui la décrit).

**2. Copier les fichiers dans l'app :**

```
cd ~/TetrisGilligan
mkdir -p macos/Sources/BlocFugeur3D/Eclairage
cp contrib/eclairage/Sources/*.swift contrib/eclairage/Integration/EclairageApp.swift macos/Sources/BlocFugeur3D/Eclairage/
cp contrib/eclairage/apercu-integration/patche/GlobeRenderer.swift contrib/eclairage/apercu-integration/patche/GlobeShaders.swift macos/Sources/BlocFugeur3D/Globe/
```

(Ou, au lieu du second `cp` : `patch -p0 < contrib/eclairage/patches/GlobeRenderer.swift.diff`, puis la même commande pour `GlobeShaders.swift.diff`.)

Puis compiler comme d'habitude (`./build-gilligan.sh` ou `swift build -c release --product BlocFugeur3D`).
Les tests `tests-story` de `build-gilligan.sh` ne compilent pas `GlobeRenderer.swift`, donc ils ne changent pas.
Un script qui compile **un sous-ensemble** de fichiers avec `GlobeRenderer.swift` doit aussi recevoir les 5 fichiers du dossier `Eclairage/`.

**3. Ce que le patch change, exactement** (pour vérifier ou le refaire à la main) :

*GlobeShaders.swift (6 fragment shaders de l'île, rien d'autre) :*
- Insère `\(eclMetalPrelude)` juste après la ligne `constant float2 gCorners[6] = …;`.
- `globe_islandSkyFS`, `globe_terrainFS`, `globe_oceanFS`, `globe_palmFS`, `globe_meshFS`, `globe_persoFS` reçoivent deux paramètres de plus : `constant EclU& ecl [[buffer(7)]]` et `depth2d<float> eclCarte [[texture(7)]]` (le ciel ne reçoit que `ecl`).
- Dans le terrain, les maillages, les palmiers et les personnages, les lignes `diff / amb / spec / col` sont remplacées par un appel à `ecl_eclairer(...)`, avec les mêmes réglages de matériau qu'avant (wrap, brillance, Jell-O) ; les reflets du sable mouillé et les paillettes s'éteignent dans l'ombre.
- Dans l'océan : le ciel réfléchi passe par `ecl_ciel`, l'eau reçoit l'ombre (`shO`) et un peu de lave et d'éclair.
- Le ciel de l'île passe par `ecl_ciel`.

*GlobeRenderer.swift :*
- Une propriété `let ecl: EclairageGPU`, créée dans `init` juste après `makeComposite(.bgra8Unorm)`, avec les vertex shaders `globe_meshVS`, `globe_persoVS` et `globe_palmVS`.
- La ligne `u.sunDir.w *= 1 + 1.4 * sfx.fx.flashIntensity` devient `1 + ecl.reglages.eclairDansSoleil * …` (le reste de l'éclair est maintenant la lumière bleutée).
- Juste avant `// --- passe scène HDR` : en mode île, `ecl.preparer(EclEntrees(frame: f, cratere: layout.crater, fx: storyFX?.fx))`, puis `protoRange`, `uploadProtos` et `pg.prepare(...)` (déplacé ici), puis la passe d'ombre `ecl.encoderOmbres(cb) { … }`. Elle rejoue les mêmes dessins que la scène (décor statique, maillages de l'histoire, personnages opaques et radeau-Sam, palmiers), avec une copie des uniformes où `viewProj` est remplacé par la matrice du soleil.
- Au début de la branche île de la passe de scène : `ecl.lier(e)`.
- Dans la passe de scène, l'appel `pg.prepare(...)` est retiré (il est fait avant la passe d'ombre).

**Réglages utiles** (dans `renderer.ecl.reglages`, modifiables à chaud) :

| Réglage | Défaut | Effet |
|---|---|---|
| `qualite` | `.moyenne` | `.basse` = carte 1024², 4 échantillons (Mac modeste) ; `.haute` = 2048², 12 échantillons. |
| `forceOmbre` | 0,8 | 0 = pas d'ombre, 1 = ombre très dure. |
| `rayonOmbreMin` / `Max` / `Facteur` | 14 / 110 m / 0,9 | Taille de la zone ombrée autour du point visé (distance caméra × 0,9). Au-delà, l'ombre s'efface doucement. |
| `penombre`, `biaisNormale`, `biaisPente` | 1,4 / 1,6 / 2,0 | Douceur des bords ; anti « acné » d'ombre. |
| `intensiteLave`, `demiPorteeLave`, `porteeLave` | 3 / 180 m / 1400 m | Lueur : environ 0,7 à 300 m du cratère, 0,33 à 450 m (le soleil de l'île vaut 1,8). |
| `intensiteEclair`, `eclairDansSoleil`, `eclairCiel` | 2,6 / 0,5 / 0,12 | Force du flash bleuté, part gardée dans le soleil, part dans le ciel. |
| `voileCendres`, `melangeCendres`, `assombrissementCendres` | 0,35 / 0,6 / 0,3 | Soleil voilé, ciel cendré et assombri pendant l'éruption. |
| `ombresActives` (sur `ecl`) | `true` | `false` coupe la passe d'ombre (la lave, les éclairs et le ciel restent). |

## Budget de performance (60 images par seconde = 16,67 ms par image)

- **Une seule lumière projette des ombres** : le soleil. La lave et les éclairs n'en projettent pas (une lumière ponctuelle avec ombre coûterait 6 cartes).
- **Shadow map** : 2048 × 2048 en `depth32Float`, soit 16 Mo de mémoire GPU, une seule zone (pas de cascades), qui suit le point visé. Un texel fait de 1,4 cm (zone de 14 m) à 10,7 cm (zone de 110 m). En qualité basse : 1024², 4 Mo.
- **Objets qui projettent une ombre** : décor statique, maillages de l'histoire, personnages et radeau-Sam (au même niveau de détail que la scène), palmiers. **N'en projettent pas** : le terrain (le volcan n'a pas besoin d'ombrer la plage, le soleil est à environ 44° de hauteur), l'océan, la chute, la brume, le Jell-O translucide et les particules.
- **Filtre** : 8 échantillons `sample_compare` (chacun fait une moyenne matérielle de 2 × 2), seulement dans les 6 shaders de l'île.
- **Mesures** (Apple M5 Max, toute la séquence de l'île, 588 images par mesure, temps GPU par image) :

| Résolution | Avant (moy. / p95) | Après (moy. / p95) | Coût ajouté |
|---|---|---|---|
| 1600 × 900 | 1,08 / 1,79 ms | 1,20 / 1,84 ms | +0,12 ms en moyenne (+11 %) |
| 3456 × 2234 (Retina 16 po) | 2,77 / 3,91 ms | 3,35 / 4,53 ms | +0,58 ms en moyenne (+21 %) |

  Mesures de la vérification de 11 h 48 (Mac calme). Une 2e mesure à 11 h 58, pendant que d'autres programmes tournaient sur le Mac, a donné 1,09 → 1,27 ms (p95 1,64 → 1,91 ms, pire image 10,4 ms) en 1600 × 900 et 3,55 → 4,77 ms (p95 5,01 → 7,54 ms) en Retina : le budget tient aussi.
  Dans tous les cas, « après » reste sous le budget de 16,67 ms : pire image mesurée 10,4 ms (pic isolé), 95 % des images sous 7,6 ms, même en Retina avec le Mac occupé. L'éclairage ajoute environ 10 à 20 % au temps GPU de l'île. Sur un Mac beaucoup moins puissant, si l'app est déjà juste à 60 i/s, passer à `qualite = .basse` (carte 4 fois plus petite, filtre 2 fois moins cher) ou mettre `ombresActives = false`.
- **CPU** : `EclModele.calculer` prend environ 1 µs par image ; aucune allocation par image.

## Vérification

Ouvrir une fenêtre Terminal et lancer `zsh ~/TetrisGilligan/contrib/eclairage/verifier.command`. Le journal est dans `logs/dernier.log`.
`verifier.command tests` lance seulement les étapes 0 à 5 ; `verifier.command harness` lance seulement les étapes 6 à 8.

0. Régénère le patch depuis les sources actuelles de l'app.
1. Typecheck du module seul (Swift 6, concurrence stricte).
2. Typecheck du module et du pont avec **toutes** les sources actuelles de l'app : pas de collision de noms.
3. Typecheck de **toute l'app avec l'intégration appliquée** (les copies patchées à la place des originaux).
4. et 5. Compilation et exécution des tests headless (29 vérifications).
6. Compilation des bancs d'essai avant et après.
7. Captures 1600 × 900.
8. Mesures en Retina, sans PNG.

Dernier résultat (26 nov., 11 h 58) : `BILAN : patch=0 · typecheck module=0 · avec app=0 · app patchée=0 · build tests=0 · tests=0 · harness avant=0 · harness après=0 · rendu après=0` (0 = réussi), tests : 29 OK, 0 ÉCHEC. Le patch a été appliqué sur la version de `GlobeShaders.swift` déjà corrigée par contrib/ecume.

## Captures

- `captures/avant/` et `captures/apres/` : la vraie scène, 1600 × 900, aux mêmes instants : 01 arrivée (6 s), 02 et 03 plage des naufragés (21 et 22,5 s), 04 séisme et lave (25 s), 05 et 06 radeau (31 et 35 s), 07 débarquement (46 s), 08 Sam radeau (49 s), 09 coup de fesses (54,5 s), 10 éclair (premier flash > 0,6). Les fichiers `mesures-*.txt` donnent le temps GPU de chaque capture.
- `captures/comparaisons/` : chaque paire côte à côte (avant à gauche, après à droite), réduite de moitié.
- `captures/scene-essai/` : la scène d'essai des tests (pilier, palmier, radeau) : sans ombres, avec ombres, avec lave, avec lave et éclair.

Ce qu'on voit : les ombres des naufragés, des rochers et de la bûche sur la plage (03), celles des palmiers sur l'herbe (02), celles du radeau-Sam et des passagers (07), le ciel cendré et la lueur chaude pendant l'éruption (04, 05), et le flash bleuté de l'éclair (10).

## Limites connues

- L'ombre couvre une zone de 14 à 110 m autour du point visé. Dans les plans très larges (arrivée, orbite du radeau vue de loin), les ombres lointaines s'effacent : à cette distance, elles feraient moins d'un pixel.
- Le Jell-O translucide ne projette pas d'ombre.
- Le globe (avant l'arrivée sur l'île) n'est pas touché.
- Fichiers de travail que je n'ai pas effacés (règle : aucune suppression) : `logs/livraison-1.tgz`, `logs/caps-1.tgz`, `logs/caps-2.tgz`, `logs/caps-3.tgz`, `logs/livraison-2.tgz`, `logs/livraison-3.tgz` (archives de transfert), et `build/` (binaires de test). On peut les supprimer sans risque.
