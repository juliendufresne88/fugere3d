> **EXEMPLE — journal SYNTHÉTIQUE généré par gen_exemple.py. Ces chiffres ne sont PAS une mesure du jeu.**

# Mesure en jeu des gags 3D

- Journal lu (lecture seule) : `/Users/juliendufresne/TetrisGilligan/contrib/camera-gags-3d/v3/_tmp/mesure-tests/tester-20261126-150906/journal-EXEMPLE.log` (3958 lignes)
- Analyse faite le 2026-11-26 15:09:07
- Passes trouvées : 1
- Étiquette : EXEMPLE synthétique (tester.sh)

Temps d'image = intervalle CPU entre deux images (GlobePerf). « fps p1 » = 1000 / p99 des temps d'image (le 1 % d'images les plus lentes). GPU = gpuEndTime − gpuStartTime du command buffer de l'image.

## Passe 1

Repères du journal :
- `19999.000 gags 3D : profondeur de la scène prêtée (v3) [EXEMPLE]`

### Par gag (temps lentille ; histoire = lentille + 10 s)

| gag | début s | fin s | images | i/s moy | i/s p1 | dt p1 ms | dt p50 ms | dt p99 ms | dt max ms | > 20 ms | GPU moy ms | GPU p99 ms | GPU max ms | source |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| pigeon | 0.00 | 4.00 | 238 | 59.62 | 58.94 | 16.37 | 16.67 | 16.97 | 42.00 | 1 | 6.00 | 6.00 | 6.00 | perfimg (par image) |
| vitre | 0.90 | 8.40 | 439 | 58.47 | 40.00 | 16.37 | 16.67 | 25.00 | 42.00 | 21 | 6.75 | 9.00 | 9.00 | perfimg (par image) |
| plumes | 0.90 | 5.40 | 261 | 57.99 | 40.00 | 16.37 | 16.67 | 25.00 | 42.00 | 16 | 6.31 | 9.00 | 9.00 | perfimg (par image) |
| etoiles | 1.00 | 3.40 | 143 | 59.37 | 58.94 | 16.37 | 16.67 | 16.97 | 42.00 | 1 | 6.00 | 6.00 | 6.00 | perfimg (par image) |
| salete | 0.90 | 7.50 | 385 | 58.26 | 40.00 | 16.37 | 16.67 | 25.00 | 42.00 | 21 | 6.86 | 9.00 | 9.00 | perfimg (par image) |
| punk | 4.00 | 9.35 | 311 | 58.13 | 40.00 | 16.37 | 16.67 | 25.00 | 25.00 | 20 | 7.06 | 9.00 | 9.00 | perfimg (par image) |
| raclette | 4.80 | 6.80 | 110 | 55.00 | 40.00 | 16.37 | 16.77 | 25.00 | 25.00 | 20 | 8.97 | 9.00 | 9.00 | perfimg (par image) |
| baguette | 6.80 | 8.60 | 108 | 60.00 | 58.94 | 16.37 | 16.67 | 16.97 | 16.97 | 0 | 6.03 | 6.00 | 9.00 | perfimg (par image) |
| etincelles | 6.80 | 8.60 | 108 | 60.00 | 58.94 | 16.37 | 16.67 | 16.97 | 16.97 | 0 | 6.03 | 6.00 | 9.00 | perfimg (par image) |
| reflet | 8.40 | 9.00 | 36 | 59.97 | 58.94 | 16.37 | 16.67 | 16.97 | 16.97 | 0 | 6.00 | 6.00 | 6.00 | perfimg (par image) |
| vitesse | 8.60 | 9.20 | 36 | 60.01 | 58.94 | 16.37 | 16.67 | 16.97 | 16.97 | 0 | 6.00 | 6.00 | 6.00 | perfimg (par image) |
| tambours | 20.00 | 23.60 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |
| ailes | 23.05 | 25.45 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |
| sable | 25.75 | 27.00 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |
| flash | 0.90 | 1.05 | 8 | 50.42 | 24.85 | 16.37 | 16.72 | 40.25 | 42.00 | 1 | 6.00 | 6.00 | 6.00 | perfimg (par image) |
| noir | 26.00 | 27.00 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |

### Par phase

| phase | taille | images | durée s | i/s moy | pire ms | > 20 ms | dt p1 ms | dt p99 ms | GPU moy ms | GPU p99 ms | GPU max ms | triangles max | source |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| stars | 3456×2234 | 120 | 2.00 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| zoom | 3456×2234 | 119 | 1.98 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| orbit | 3456×2234 | 179 | 2.98 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| descent | 3456×2234 | 120 | 2.00 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| arrivee-ile | 3456×2234 | 599 | 9.98 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| vol-stationnaire-gags | 3456×2234 | 588 | 10.00 | 58.80 | 42.00 | 21 | 16.37 | 25.00 | 6.56 | 9.00 | 9.00 | 38092 | perf (agrégé) + perfimg |
| plage-naufrages | 3456×2234 | 179 | 2.98 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| seisme-sauvetage | 3456×2234 | 839 | 13.98 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| orbite-radeau | 3456×2234 | 360 | 6.00 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| debarquement-banc | 3456×2234 | 300 | 5.00 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| orbite-sam | 3456×2234 | 300 | 5.00 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| coup-de-fesses | 3456×2234 | 180 | 3.00 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |
| fondu-noir | 3456×2234 | 59 | 0.98 | 60.00 | 17.00 | 0 | 16.37 | 16.97 | 6.00 | 6.00 | 6.00 | 38092 | perf (agrégé) + perfimg |

> **EXEMPLE — données synthétiques, pas une mesure du jeu.**

