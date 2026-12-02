# Crédits — CameraGags3DGilligan v2

## Code (v2)
Code écrit par Mousse de nombril pour Master-Bait · LaVerge et Julien Dufresne, le 26 nov. 2026, sous licence **CC0 1.0**
(domaine public) : réfraction, soft particles, polissage, synthèse sonore, banc, tests et outils.

## Sons (nouveaux en v2)
Les **17 sons** de `assets/sounds/*.wav` (un par gag, plus la cymbale des tambours) sont **synthétisés localement** par
`Sources/CameraGags3DGilligan/G3DSounds.swift`, à partir d'oscillateurs, de bruit pseudo-aléatoire déterministe, de filtres passe-bas
et d'enveloppes. Ils ont été générés par `g3d-tools sons` le 26 nov. 2026. **Aucun fichier audio externe, aucun service en ligne,
pas d'ElevenLabs.** Licence : **CC0 1.0**.
Les idées de timbres (bonk, craquement, gazouillis, grincement, whoosh) reprennent celles du petit synthé du module 2D
(`contrib/camera-gags/Sources/GagAudio.swift`, `GagSynth`, même projet). Aucun échantillon n'a été copié.

## Visuels
Le v2 n'ajoute **aucun asset visuel**. L'atlas `assets/gags3d_atlas.png` / `.json` est une copie conforme de la v1 :
- Kenney « Particle Pack » (CC0 1.0, https://kenney.nl/assets/particle-pack) ;
- cases générées par le script v1 `make_atlas.py` (CC0).
Le détail complet des sources de l'atlas se trouve dans `CREDITS-v1.md` (copie du `CREDITS.md` de la v1).

## Outils
Apple Swift 6.3.2, Metal (shaders compilés à l'exécution), swift-testing, AVFoundation, CoreGraphics, CoreText et ImageIO.
