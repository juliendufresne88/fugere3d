# Crédits — CameraGags3DGilligan (gags de lentille en 3D, Tetris Gilligan)

## Textures (atlas `assets/gags3d_atlas.png`)

### Kenney — Particle Pack (CC0 1.0)
- Page : https://kenney.nl/assets/particle-pack
- Licence vérifiée sur la vraie page le 26 nov. 2026 à 11 h 47 (heure de Toronto) : ligne « License » →
  « Creative Commons CC0 », lien vers https://creativecommons.org/publicdomain/zero/1.0/ (page enregistrée :
  `_raw/kenney_particle-pack_page_20261126.html`, journal `_logs/01_assets.log`).
- Licence dans l'archive (`_raw/kenney/License.txt`) : « Particle Pack (1.1) by Kenney Vleugels (Kenney.nl) …
  License (Creative Commons Zero, CC0) http://creativecommons.org/publicdomain/zero/1.0/ — You may use these assets
  in personal and commercial projects. Credit (Kenney or www.kenney.nl) would be nice but is not mandatory. »
  Crédits additionnels cités par l'archive (gabarits de filtres) : Indigo Ray, Craig Nisbet, Zoltan Erdokovy, Heliagon,
  ThreeDee, Killst4r, Tim2501.
- Archive : la même que celle déjà téléchargée par le module particules, lue en lecture seule :
  `contrib/particules/_raw/kenney_particle-pack.zip`. Les PNG utilisés sont recopiés dans `_raw/kenney/`.

| Fichier | Case de l'atlas | SHA-256 |
|---|---|---|
| `kenney_particle-pack.zip` (archive complète) | — | `b631d4b07f7002549fdcf155f01141ad482f79f3440e4e301eed49ce5f1d8958` |
| `License.txt` | — | `f9e70b81d8cc07c4e07c9f2eff1d94fd371a06070b18cb67c651c41158ec2975` |
| `PNG (Black background)/dirt_01.png` | 0 `dirtA` (taches sur la vitre) | `2bfbb14d4f99982db4712d224bcef3157e7035d09d3b76cb09b64e19946be6d7` |
| `PNG (Black background)/dirt_02.png` | 1 `dirtB` (taches) | `64c4d7d7f529e9ce78929ebf5b312b664ac177cfb63b943f5f2fa2b9bffe9452` |
| `PNG (Black background)/scratch_01.png` | 2 `scratch` (micro-rayures de la vitre) | `967678017abda8e0e55e320a268e166e293efa231f71ff774b523b282556caa0` |
| `PNG (Black background)/star_01.png` | 3 `star` | `fa4440aefefcf5eea5cb816194a216d865e241fc1c8794ed526dc006ac9bd397` |
| `PNG (Black background)/star_06.png` | 4 `sparkle` (étincelles) | `4b55a5f4e03ab541b3d6b81a1b0f41c1e30f700144e1fcf204e4bec31fa1ae73` |
| `PNG (Black background)/light_01.png` | 5 `glow` (lueur baguette / tambours) | `c9e0e947892b87cb71e110e60d85798810142b11aed154542c50b17dc93033b0` |
| `PNG (Black background)/trace_01.png` | 6 `trace` (traits de vitesse) | `fb5857094cacdfaed6886ab48f545a13a64d6fe646030b124b2e334705d7f408` |
| `PNG (Black background)/smoke_04.png` | 7 `smoke` (bouffée de sable) | `5a529ca033f2ea99f49cead4cb6618acf534d19d4472ca34e879776bd18c9cd3` |
| `PNG (Black background)/circle_05.png` | 8 `soft` | `05e87b80ad4e65ddc0904f91f8520bb22059ca05c053ec7f5c780118e1294012` |
| `PNG (Black background)/magic_02.png` | 9 `magic` | `5aa9465da6c2ca15620e4f1f8f94cf141feb02b8274689d6ae36796484339ae5` |

Transformation (`_tools/make_atlas.py`) : redimensionnement 512 → 256 px (Lanczos), luminance → alpha, RGB blanc
(la couleur est donnée par le shader).

### Textures générées (CC0 1.0 — Mousse de nombril, 2026)
Générées par `_tools/make_atlas.py` (graine fixe 20261126) : case 10 `feather`, 11 `sandNoise` (aussi la mousse de
la raclette), 12 `crackNoise`. Cases 13–15 vides.

### Fichiers livrés
| Fichier | SHA-256 |
|---|---|
| `assets/gags3d_atlas.png` (1024×1024 RGBA, 4×4 cases) | `5b4a28964215d82a4beaf0d32f41bbb39265deff2a96d71d9446c518d1c11fbd` |
| `assets/gags3d_atlas.json` (index des cases + SHA-256 des sources) | `c8331e5a910b8e34daed75bab2ac147c14f238e83d2f01c748e2b9e4615edfe4` |

## Modèles 3D
**Aucun modèle externe.** Pigeon, punk (tête, crête, lunettes, blouson clouté, bras, main), raclette, baguette,
étoiles, tambours + baguettes + cymbale, bouts d'aile de Gilligan, plumes, talus et grains de sable sont des maillages
low-poly **générés par le code** (`Sources/CameraGags3DGilligan/G3DMeshes.swift`), CC0 1.0 — Mousse de nombril, 2026.
Les formes et couleurs reprennent les sprites 2D de `contrib/camera-gags` (Madame Proprette Kosinski).

## Code
Shaders (vitre à craques avec normales et réfraction, éclairage, sprites), mise en scène 3D et décor de
prévisualisation : écrits pour ce module (CC0 1.0). Les formules de temps et de trajectoire (`G3DLensModel.swift`)
sont reprises à l'identique de `contrib/camera-gags` (LensOverlay / GagParticles) pour garder le même minutage.
