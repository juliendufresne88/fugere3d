# Crédits — Tetris Gilligan (mode caché de Bloc Fugère 3D, Krackhead Productions)

- Texture terrestre `earth_color.jpg` : NASA Goddard Space Flight Center Scientific Visualization Studio,
  « Blue Marble » 2048×1024, https://svs.gsfc.nasa.gov/vis/a000000/a002900/a002915/bluemarble-2048.png
  — imagerie NASA, domaine public (NASA media usage guidelines). Non utilisée au jalon A (prévue pour la Terre 3D).
- Fanfare `gilligan_transition.wav` et bruitages (pets, bonk, Jell-O, raclette, étincelles, whoosh, percussions, sable) :
  synthèse procédurale originale (script `macos/gilligan-assets/make_audio.py`), aucune mélodie existante reprise.
- Personnages, décor de l'île, trou noir, bouclier Jell-O : dessin vectoriel original (Core Graphics), aucun élément de la série
  ni ressemblance avec des acteurs.

## Jalon D — textures réalistes, particules, sons (26 nov. 2026)

### Textures 1K (diffuse + normale), `macos/globe-assets/story/NN_diff.jpg` / `NN_nor.jpg` (≈ 5 Mo au total)
Toutes CC0 1.0 (domaine public, https://creativecommons.org/publicdomain/zero/1.0/). Recadrées / redimensionnées en 1024²,
JPG ; tissu, peau et polaire convertis en niveaux de gris pour être teintés par personnage.

| N° | Matériau | Source | Auteur(s) |
|---|---|---|---|
| 00 | sable sec (plage, banc, jeu de l'île) | Poly Haven « Dense Sand » https://polyhaven.com/a/dense_sand | Dimitrios Savva |
| 01 | sable mouillé | Poly Haven « Damp Beach Sand » https://polyhaven.com/a/damp_beach_sand | Dimitrios Savva |
| 02 | jungle / herbe | Poly Haven « Leafy Grass » https://polyhaven.com/a/leafy_grass | Charlotte Baglioni |
| 03 | roche volcanique | Poly Haven « Dark Rock 02 » https://polyhaven.com/a/dark_rock_02 | Amal Kumar |
| 04 | écorce des cocotiers | Poly Haven « Palm Tree Bark » https://polyhaven.com/a/palm_tree_bark | Dimitrios Savva, Rico Cilliers |
| 05 | palmes | ambientCG « Leaf 001 » https://ambientcg.com/view?id=Leaf001 | ambientCG |
| 06 | vêtements (tissu) | Poly Haven « Denim Fabric » https://polyhaven.com/a/denim_fabric | Rob Tuytel |
| 07 | peau / cuir | Poly Haven « Leather White » https://polyhaven.com/a/leather_white | Rob Tuytel |
| 08 | plumes de Sam / laine | Poly Haven « Knitted Fleece » https://polyhaven.com/a/knitted_fleece | colormass, Rico Cilliers |
| 09 | bois (cabane, tronc) | Poly Haven « Brown Planks 05 » https://polyhaven.com/a/brown_planks_05 | Rob Tuytel |

### Particules (module de Mousse de nombril, `contrib/particules`, copié dans `Particules/`)
Atlas `particules_atlas.png` : cases tirées du **Kenney Particle Pack 1.1** (CC0 1.0, https://kenney.nl/assets/particle-pack)
+ cases générées par le module. Détail, URL et SHA-256 : `contrib/particules/CREDITS.md`.

### Sons de la séquence (module de Madame Proprette, `contrib/audio`, copié dans `Audio/`)
13 sons + boucle tropicale **entièrement synthétisés en code**, composition originale ; aucun échantillon externe.

### Personnages (module de Mardàmanger, `contrib/personnages`, copié dans `Personnages/`)
Maillages procéduraux originaux ; aucun élément de la série ni ressemblance avec des acteurs.

### Feuille de cannabis du fondu en blocs
Dessin procédural original (Core Graphics), aucun fichier externe.

## Jalon E — personnages v2 (module de Mardàmanger, `contrib/personnages/v2`, copié dans `PersonnagesV2/`)
Maillages, visages peints et code : créations originales générées par code, CC0 (voir
`contrib/personnages/v2/CREDITS.md`). Textures photo CC0 des atlas : Poly Haven — Cotton Jersey, Knitted Fleece,
Crepe Satin, Rough Linen, Poly Wool Herringbone, Curly Teddy Natural (colormass, Rico Cilliers) ; Denim Fabric,
Brown Leather, Fine Grained Wood (Rob Tuytel) ; Thatch Roof Angled (Rob Tuytel, Dimitrios Savva) ;
ambientCG — Wicker004, Leather026 (Lennart Demes). Recoloration des atlas pour reprendre les figurines du jeu
(`tools-gilligan/retint.py`, nos modifications, CC0). Bob de Sam : maillage procédural original.
Aucun élément de la série ni ressemblance avec des acteurs réels.

## Revue audio ElevenLabs (non intégrée au jeu)
`audio-review/` : sons et musiques générés le 26 nov. 2026 avec l'API ElevenLabs (eleven_text_to_sound_v2 et
music), prompts originaux, aucune mélodie protégée. Seulement pour écoute ; rien n'est utilisé par le jeu.

## Ajouts du 26 nov. (midi)
- Éclairage et ombres : La Tannante (contrib/eclairage), tout en code, aucune ressource externe.
- Personnages v3 : Mardàmanger (contrib/personnages/v3), textures CC0 (voir contrib/personnages/v3/CREDITS.md).
- Gags caméra 3D : Mousse de nombril (contrib/camera-gags-3d), atlas CC0 (Kenney + cases générées, voir contrib/camera-gags-3d/CREDITS.md).

## Pong 3D caché — ciel spatial A5 (lot de Mardàmanger, 30 nov. 2026)

Textures livrées dans le Pong 3D embarqué, dossier `Contents/Resources/planete/`
(fichier `LICENCE.txt` identique aussi à la racine du projet complet :
`CREDITS-PONG-A5-LICENCE.txt`). Licence : domaine public (œuvres de la NASA).

- `terre-3840.jpg` — « Whole world - land and oceans » (NASA Visible Earth / Blue Marble, Earth Observatory).
  Source : https://commons.wikimedia.org/wiki/File:Whole_world_-_land_and_oceans_12000.jpg
  Téléchargé le 30 nov. 2026, vignette 3840 px de Wikimedia Commons.
- `terre-2048.jpg` — même carte, redimensionnée en 2048×1024. Livrée avec A5-ciel-espace-x2 le 30 nov. 2026.
- `lumieres-nuit-2048.jpg` — « The earth at night » / Earth at Night 2012, NASA Earth Observatory
  (composite VIIRS / Suomi NPP, avril et octobre 2012).
  Source : https://commons.wikimedia.org/wiki/File:The_earth_at_night.jpg
  Licence : domaine public (œuvre de la NASA, PD-USGov-NASA). Livrée avec A5-ciel-espace-x2 le 30 nov. 2026.

Nuages, atmosphère, lumières et marqueurs du ciel A5 : procéduraux (shaders `PlanetTravel.swift` et `SectionCielEspace.swift`).
