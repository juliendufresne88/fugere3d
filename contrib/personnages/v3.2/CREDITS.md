# Crédits — Tetris Gilligan · contrib/personnages/v3.2

**v3.2 : aucune nouvelle source externe.** Les doigts, sourcils, paupières, narines, lèvres, plis, coutures et bords sont
de la géométrie générée par code ; les 3 nouvelles tuiles (`sourcils` : mèches procédurales, `levres` et `bouche_int` :
couleurs unies grainées) sont des motifs procéduraux originaux (CC0). Les sources photographiques sont exactement celles de la v3.1
(`resume.json` → `sources_utilisees`, inchangé).

Toutes les textures sont sous licence **CC0 1.0 Universal** (domaine public) :
<https://creativecommons.org/publicdomain/zero/1.0/>. Aucune attribution n'est exigée ; elle est donnée par courtoisie.
Aucun compte créé, aucun achat. Les images sources ont été recadrées, redimensionnées et teintées
(luminance du motif × couleur originale), puis rangées dans les atlas 1024 × 1024 (`Resources/personnages/*_atlas.png`)
ou dans les 4 textures répétables 1024 × 1024 de la plage (`Resources/plage/plage_*.png`).

Les maillages, les visages peints, les motifs et le code sont des créations originales générées par code
(`Tools/generateur/`), placées sous CC0 par leur auteur. Style original : aucune ressemblance voulue avec des
acteurs réels, aucun costume ni élément protégé.

## Textures photographiques (personnages, v3)

Seules les sources ci-dessous sont utilisées par les atlas v3 (vérifié : `resume.json` → `sources_utilisees`).
Les couleurs sont celles des figurines 2D du jeu (`GilliganMode.drawCharacter`), reprises dans `tg_chars.FIG`.

| Clé (tg_tex.py) | Usage v3 | Banque | Page | Fichier téléchargé (1K) | Auteurs |
|---|---|---|---|---|---|
| jersey | casquette blanche et bandeau noir du capitaine, haut rose de Mary Ann, pantalon blanc, ceinture noire, bandeau rouge et espadrilles de Daniel San, bob blanc de Sam | Poly Haven — Cotton Jersey | https://polyhaven.com/a/cotton_jersey | cotton_jersey_diff_1k.jpg | colormass, Rico Cilliers |
| tricot | chandail bleu du capitaine, chandail rouge de Sam | Poly Haven — Knitted Fleece | https://polyhaven.com/a/knitted_fleece | knitted_fleece_diff_1k.jpg | colormass, Rico Cilliers |
| denim | jean de Mary Ann | Poly Haven — Denim Fabric | https://polyhaven.com/a/denim_fabric | denim_fabric_diff_1k.jpg | Rob Tuytel |
| lin | pantalon beige du capitaine, chemise blanche et pantalon foncé du professeur, haut blanc et revers de Daniel San | Poly Haven — Rough Linen | https://polyhaven.com/a/rough_linen | rough_linen_diff_1k.jpg | colormass, Rico Cilliers |
| satin | robe verte de Ginger, élastiques des couettes de Mary Ann | Poly Haven — Crepe Satin | https://polyhaven.com/a/crepe_satin | crepe_satin_diff_1k.jpg | colormass, Rico Cilliers |
| cuir | bottes du capitaine, sandales de Ginger | Poly Haven — Brown Leather | https://polyhaven.com/a/brown_leather | brown_leather_diff_1k.jpg | Rob Tuytel |
| boucle | mèches frisées (cheveux de Ginger, du professeur ; noix de coco), via `hair(curly=True)` | Poly Haven — Curly Teddy Natural | https://polyhaven.com/a/curly_teddy_natural | curly_teddy_natural_diff_1k.jpg | colormass, Rico Cilliers |
| osier | panier de Mary Ann | ambientCG — Wicker004 | https://ambientcg.com/a/Wicker004 | Wicker004_1K-JPG_Color.jpg | ambientCG (Lennart Demes) |
| cuir2 | visière noire du capitaine, ceinture du capitaine, souliers du professeur et de Mary Ann | ambientCG — Leather026 | https://ambientcg.com/a/Leather026 | Leather026_1K-JPG_Color.jpg | ambientCG (Lennart Demes) |

Plus utilisées en v3 (pièces retirées) : Poly Wool Herringbone (gilet du professeur), Fine Grained Wood (canne à pêche),
Thatch Roof Angled du pack mardamanger (chapeau de Ginger). Elles restent créditées dans `../v2/CREDITS.md`.

## Textures de la scène de plage (optionnelle)

| Fichier livré | Source | Page | Auteurs |
|---|---|---|---|
| plage_sable.png | Poly Haven — Coast Sand 01 (coast_sand_01_diff_1k.jpg), rendue tuilable | https://polyhaven.com/a/coast_sand_01 | Rob Tuytel |
| plage_eau.png | Pack mardamanger — `eau/eau-lac_albedo.jpg` (procédural CC0 de l'auteur du pack), teintée turquoise | — | auteur du pack (CC0) |
| plage_tronc.png | Poly Haven — Palm Tree Bark (palm_tree_bark_diff_1k.jpg), aussi pour les noix de coco | https://polyhaven.com/a/palm_tree_bark | Dimitrios Savva, Rico Cilliers |
| plage_palme.png | Pack mardamanger — `feuillage/feuille-arbre_albedo.jpg` (ambientCG — Leaf001), détail recadré + nervure | https://ambientcg.com/a/Leaf001 | Lennart Demes / ambientCG |

## Motifs procéduraux originaux (CC0, générés par `tg_tex.py`)

Peau (grain + joues), cheveux (mèches), plumes de Sam (rangées d'écailles de plumes), yeux (iris / pupille / reflet),
dégradés du bec (orange → bout rouge, v3), Jell-O vert translucide (alpha, v3), métal (lunettes, insigne doré, boucles),
écailles (pattes orange), quadrillage vichy léger du haut de Mary Ann (v3.1), couleurs unies grainées (dont `levres` et `bouche_int`, v3.2), mèches de `sourcils` (v3.2), visages peints (v3.2 : joues, cils, taches de rousseur ; sourcils et bouche passent en géométrie ; v3.1 : sourcils, cils, bouche, joues,
grain de beauté de Ginger).

## Outils

Génération : Python 3 + NumPy + Pillow. Aperçus : Blender 4.2.3 LTS (Cycles, CPU, sans écran), script
`Tools/rendu/rendu_blender.py` ; Blender n'est PAS une dépendance du jeu. Planches et figurines 2D reconstruites :
`Tools/rendu/planches.py` et `Tools/rendu/figurines_2d.py` (Pillow), d'après le code du jeu, sans aucune image du jeu.
