# Succès de Bloc Fugère 3D

24 trophées. Les noms et les conditions viennent de `core/src/bf_succes.c`.
`game.c` émet `BF_EVT_LOCK`, `BF_EVT_CLEAR`, `BF_EVT_LEVEL` et `BF_EVT_GAMEOVER`.
`BF_EVT_HARDDROP`, `BF_EVT_HOLD`, `BF_EVT_CASCADE`, `BF_EVT_MORPH` et `BF_EVT_POWER` ne sont plus produits.

Le record de départ et la session de succès se prennent au vrai début d'une partie (`bf_partie_commence`). Le retour de pause ne les remet pas à zéro.

| Id | Nom | Déblocage |
| --- | --- | --- |
| 1 | Premiere pelletée | Première ligne (`BF_EVT_CLEAR`) |
| 2 | Quadruple de bûcheron | Quatre lignes d'un coup |
| 3 | Chaine de coffrage | Trois coupes de lignes d'affilée |
| 4 | Contremaitre | Niveau 5 |
| 5 | Roi du chantier | Niveau 10 |
| 6 | Marcotte a creuse trop creux | Pile dans la zone rouge |
| 7 | Survivant de la tempete | Sortir de la zone rouge |
| 8 | Record de la shop | Score au-dessus du record de début de partie |
| 9 | Les assurances paient pas | Fin de partie |
| 10 | Tourtiere d'Hélène | Fin de partie avec au moins 500 points |
| 11 | Joual en feu | Code FUGERE ou JOUAL |
| 12 | Cent lignes de coffrage | 100 lignes dans une partie |
| 13 | Dossier ferme par Owen | Premier changement de niveau |
| 14 | Parti trop vite | Partie commencée au niveau 9 |
| 15 | Double de shop | Deux lignes d'un coup |
| 16 | Triple honnête | Trois lignes d'un coup |
| 17 | Cinquante rangées | 50 lignes dans une partie |
| 18 | Mille dans la poche | 1000 points |
| 19 | Deux fois quatre | Deux quadruples dans la même partie |
| 20 | Série de cinq | Cinq coupes de lignes d'affilée |
| 21 | Vingt coffrages posés | 20 poses (`BF_EVT_LOCK`) dans une partie |
| 22 | Palier trois | Niveau 3 |
| 23 | Dix lignes quand même | Fin de partie avec au moins 10 lignes |
| 24 | Deux mille piasses | 2000 points |
