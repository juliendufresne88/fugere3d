# Crédits — CameraGags3DGilligan v3

## Code (v3)
Code écrit par Mousse de nombril pour Master-Bait · LaVerge et Julien Dufresne, le 26 nov. 2026, sous licence **CC0 1.0**
(domaine public) : lecture de la profondeur de la scène, réfraction selon la profondeur, soft particles près de la géométrie, décor
d'aperçu avec profondeur, banc, tests, captures et patchs d'intégration.

`Sources/CameraGags3DV2Ref/` est une **copie intégrale** des sources v2 (même auteur, CC0). Elle ne sert qu'au test d'équivalence
« sans profondeur = v2 ». `Sources/CameraGags2DRef/` est la copie du module 2D déjà utilisée par les bancs v1 et v2.

## Sons
Aucun nouveau son en v3. Les 17 sons de `assets/sounds/` sont ceux de la v2 : ils sont synthétisés localement par `G3DSounds.swift`
et sont sous licence CC0. Il n'y a ni fichier audio externe, ni service en ligne, ni ElevenLabs. Le détail est dans `CREDITS-v2.md`.

## Visuels
Aucun nouvel asset visuel en v3. Le rocher rayé et le mur quadrillé des tests sont dessinés de façon procédurale dans le shader
`g3dBackDepthFS`, uniquement pour les aperçus et les tests. L'atlas `assets/gags3d_atlas.png` est une copie conforme de celui de
la v1 : Kenney « Particle Pack », CC0 1.0, https://kenney.nl/assets/particle-pack, plus des cases générées en CC0. Le détail est
dans `CREDITS-v1.md`.

## Outils
Apple Swift 6, Metal (shaders compilés à l'exécution, l'outil `metal` est absent), swift-testing, CoreGraphics, CoreText, ImageIO,
`patch` et `diff` de macOS, Python 3 (scripts d'édition et de patch dans `_tools/`).
