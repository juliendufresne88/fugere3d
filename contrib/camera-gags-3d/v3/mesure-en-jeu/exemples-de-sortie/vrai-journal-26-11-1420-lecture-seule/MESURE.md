# Mesure en jeu des gags 3D

- Journal lu (lecture seule) : `/tmp/tg-gilligan.log` (192 lignes)
- Analyse faite le 2026-11-26 15:09:07
- Passes trouvées : 1
- Étiquette : vrai journal existant, lu en lecture seule par tester.sh

Temps d'image = intervalle CPU entre deux images (GlobePerf). « fps p1 » = 1000 / p99 des temps d'image (le 1 % d'images les plus lentes). GPU = gpuEndTime − gpuStartTime du command buffer de l'image.

## Passe 1

Repères du journal :
- `20081.771 gags 3D : prêts`

### Par gag (temps lentille ; histoire = lentille + 10 s)

| gag | début s | fin s | images | i/s moy | i/s p1 | dt p1 ms | dt p50 ms | dt p99 ms | dt max ms | > 20 ms | GPU moy ms | GPU p99 ms | GPU max ms | source |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| pigeon | 0.00 | 4.00 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| vitre | 0.90 | 8.40 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| plumes | 0.90 | 5.40 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| etoiles | 1.00 | 3.40 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| salete | 0.90 | 7.50 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| punk | 4.00 | 9.35 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| raclette | 4.80 | 6.80 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| baguette | 6.80 | 8.60 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| etincelles | 6.80 | 8.60 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| reflet | 8.40 | 9.00 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| vitesse | 8.60 | 9.20 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| tambours | 20.00 | 23.60 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |
| ailes | 23.05 | 25.45 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |
| sable | 25.75 | 27.00 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |
| flash | 0.90 | 1.05 | — | 60.00 | — | — | — | — | 42.70 | — | 7.41 | — | 14.55 | agrégé de la phase vol-stationnaire-gags (pas de p1/p99 : relancer avec TG_PERF_IMAGES=1 + integration-mesure.patch) |
| noir | 26.00 | 27.00 | — | — | — | — | — | — | — | — | — | — | — | hors jeu : commence après la fin de la fenêtre lentille (10 s) |

### Par phase

| phase | taille | images | durée s | i/s moy | pire ms | > 20 ms | dt p1 ms | dt p99 ms | GPU moy ms | GPU p99 ms | GPU max ms | triangles max | source |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| stars | 3456×2234 | 176 | 2.94 | 59.80 | 27.70 | 25 | — | — | 5.09 | — | 8.51 | 0 | perf (agrégé) |
| zoom | 3456×2234 | 420 | 6.98 | 60.20 | 23.20 | 78 | — | — | 5.69 | — | 9.85 | 0 | perf (agrégé) |
| orbit | 3456×2234 | 120 | 2.00 | 60.10 | 22.30 | 26 | — | — | 6.07 | — | 11.45 | 0 | perf (agrégé) |
| descent | 3456×2234 | 541 | 9.00 | 60.10 | 23.40 | 111 | — | — | 6.40 | — | 9.51 | 0 | perf (agrégé) |
| arrivee-ile | 3456×2234 | 599 | 9.98 | 60.00 | 32.40 | 47 | — | — | 4.92 | — | 13.28 | 38092 | perf (agrégé) |
| vol-stationnaire-gags | 3456×2234 | 595 | 9.92 | 60.00 | 42.70 | 77 | — | — | 7.41 | — | 14.55 | 38092 | perf (agrégé) |
| plage-naufrages | 3456×2234 | 178 | 2.98 | 59.80 | 29.10 | 1 | — | — | 5.89 | — | 11.90 | 59590 | perf (agrégé) |
| seisme-sauvetage | 3456×2234 | 833 | 14.00 | 59.50 | 58.50 | 98 | — | — | 7.52 | — | 15.15 | 59590 | perf (agrégé) |
| orbite-radeau | 3456×2234 | 357 | 5.97 | 59.80 | 35.80 | 14 | — | — | 6.60 | — | 10.78 | 238740 | perf (agrégé) |
| debarquement-banc | 3456×2234 | 298 | 4.99 | 59.70 | 29.50 | 42 | — | — | 7.75 | — | 9.92 | 238740 | perf (agrégé) |
| orbite-sam | 3456×2234 | 298 | 4.98 | 59.80 | 41.80 | 68 | — | — | 6.74 | — | 10.13 | 944362 | perf (agrégé) |
| coup-de-fesses | 3456×2234 | 179 | 2.99 | 59.80 | 34.70 | 35 | — | — | 5.59 | — | 13.18 | 944362 | perf (agrégé) |
| fondu-noir | 3456×2234 | 59 | 0.99 | 59.80 | 23.00 | 1 | — | — | 6.24 | — | 8.69 | 944362 | perf (agrégé) |

