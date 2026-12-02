# Contrôle audio par mesure — revue ElevenLabs (120 MP3)

Mesuré le 26 nov. 2026 sur le box (ffmpeg ebur128 + numpy). **Rien n'a été écouté à l'oreille** : ces mesures repèrent des défauts techniques, pas la qualité artistique ni la pertinence du son.

Cibles utilisées : musiques −16 LUFS, ambiances en boucle −22 LUFS, sons ponctuels −18 LUFS, true peak ≤ −1 dBTP.

## Résumé

- Fichiers : 120 (60 éléments × v1/v2) ; tous décodés à 44,1 kHz.
- Stéréo : 76 stéréo, 44 quasi mono, 0 mono.
- Écrêtage : 0 fichier(s) ; true peak > −1 dBTP : 1.
- Fichiers signalés (problèmes) : 34 sur 120 ; éléments dont les DEUX versions sont signalées : atmosphereWind, bonk, cameraGrab, drumHit0, drumHit1, drumHit2, drumHit3, featherPuff, gilligan_bonk, gilligan_percussion, gilligan_whoosh, music_debarquement.

## Fichiers suspects (problèmes mesurés)

| Scène | Élément | Version | LUFS | dBTP | Problèmes |
|---|---|---|---|---|---|
| 01-trou-noir-jello | gilligan_jello | v1 | -22.5 | -1.3 | trop faible : -22.5 LUFS (cible -18) |
| 04-globe-espace | music_globe_space | v1 | -16.2 | -3.1 | musique terne : presque rien au-dessus de 14.2 kHz |
| 04-globe-espace | atmosphereWind | v1 | -23.0 | -9.8 | v1/v2 écart de loudness 3.4 LU |
| 04-globe-espace | atmosphereWind | v2 | -26.4 | -1.2 | trop faible : -26.4 LUFS (cible -22) ; raccord de boucle : écart d'énergie 4.7 dB ; v1/v2 écart de loudness 3.4 LU |
| 05-arrivee-ile | waterfall | v1 | -21.2 | -12.2 | quasi mono (side/mid -23 dB) |
| 06-gags-camera | pigeonFlap | v1 | -22.2 | -1.4 | trop faible : -22.2 LUFS (cible -18) |
| 06-gags-camera | bonk | v1 | -26.6 | -1.3 | trop faible : -26.6 LUFS (cible -18) ; v1/v2 écart de loudness 6.8 LU |
| 06-gags-camera | bonk | v2 | -19.8 | -1.5 | v1/v2 écart de loudness 6.8 LU |
| 06-gags-camera | gilligan_bonk | v1 | -20.6 | -1.2 | son sourd pour sa catégorie : coupure ≈ 7.1 kHz, centroïde 836 Hz ; v1/v2 écart de loudness 3.3 LU |
| 06-gags-camera | gilligan_bonk | v2 | -17.3 | -2.4 | son sourd pour sa catégorie : coupure ≈ 4.7 kHz, centroïde 783 Hz ; v1/v2 écart de loudness 3.3 LU |
| 06-gags-camera | featherPuff | v1 | -22.1 | -8.5 | trop faible : -22.1 LUFS (cible -18) |
| 06-gags-camera | featherPuff | v2 | -22.3 | -10.1 | trop faible : -22.3 LUFS (cible -18) |
| 06-gags-camera | pigeonFall | v1 | -19.2 | -9.2 | son sourd pour sa catégorie : coupure ≈ 6.0 kHz, centroïde 1152 Hz |
| 06-gags-camera | gilligan_whoosh | v1 | -21.7 | -1.3 | v1/v2 écart de loudness 3.4 LU |
| 06-gags-camera | gilligan_whoosh | v2 | -18.3 | -5.4 | v1/v2 écart de loudness 3.4 LU |
| 06-gags-camera | drumHit0 | v1 | -17.3 | -2.0 | corrélation L/R négative -0.86 (risque d'annulation en mono) ; son sourd pour sa catégorie : coupure ≈ 9.0 kHz, centroïde 209 Hz |
| 06-gags-camera | drumHit0 | v2 | -18.0 | -1.3 | son sourd pour sa catégorie : coupure ≈ 5.8 kHz, centroïde 203 Hz |
| 06-gags-camera | drumHit1 | v1 | -20.5 | -1.3 | son sourd pour sa catégorie : coupure ≈ 7.0 kHz, centroïde 375 Hz |
| 06-gags-camera | drumHit1 | v2 | -20.3 | -1.3 | son sourd pour sa catégorie : coupure ≈ 9.0 kHz, centroïde 311 Hz |
| 06-gags-camera | drumHit2 | v1 | -17.2 | -1.9 | son sourd pour sa catégorie : coupure ≈ 9.4 kHz, centroïde 382 Hz |
| 06-gags-camera | drumHit2 | v2 | -17.3 | -2.2 | son sourd pour sa catégorie : coupure ≈ 9.0 kHz, centroïde 410 Hz |
| 06-gags-camera | drumHit3 | v1 | -18.0 | -2.8 | offset DC 0.013 |
| 06-gags-camera | drumHit3 | v2 | -17.2 | -2.8 | fin abrupte (-27 dBFS dans les 10 dernières ms) |
| 06-gags-camera | gilligan_percussion | v1 | -17.2 | -4.9 | corrélation L/R négative -0.57 (risque d'annulation en mono) ; son sourd pour sa catégorie : coupure ≈ 9.4 kHz, centroïde 97 Hz |
| 06-gags-camera | gilligan_percussion | v2 | -17.2 | -5.3 | son sourd pour sa catégorie : coupure ≈ 9.0 kHz, centroïde 94 Hz |
| 06-gags-camera | cameraGrab | v1 | -24.6 | -1.2 | trop faible : -24.6 LUFS (cible -18) ; v1/v2 écart de loudness 4.7 LU |
| 06-gags-camera | cameraGrab | v2 | -29.3 | -1.4 | trop faible : -29.3 LUFS (cible -18) ; v1/v2 écart de loudness 4.7 LU |
| 08-seisme-engloutissement | earthquakeRumble | v2 | -18.6 | -6.2 | trop fort : -18.6 LUFS (cible -22) ; quasi mono (side/mid -29 dB) |
| 08-seisme-engloutissement | tectonicCrack | v2 | -17.3 | -2.0 | silence de tête 0.45 s (retard au déclenchement) |
| 08-seisme-engloutissement | volcanoRumble | v1 | -19.2 | -5.2 | quasi mono (side/mid -25 dB) |
| 08-seisme-engloutissement | islandSinking | v1 | -18.1 | -2.6 | silence de tête 0.12 s (retard au déclenchement) |
| 11-debarquement | music_debarquement | v1 | -16.1 | -4.2 | musique terne : presque rien au-dessus de 13.5 kHz |
| 11-debarquement | music_debarquement | v2 | -16.2 | -5.1 | musique terne : presque rien au-dessus de 14.6 kHz |
| 13-coup-de-fesses-grille | cameraButtKick | v1 | -19.0 | -0.3 | true peak -0.3 dBTP > −1 |

## Remarques (sans gravité)

Sons ponctuels quasi mono (normal pour un impact), silences de fin (le son s'arrête avant la fin du fichier), dynamique large.

| Élément | Version | Remarques |
|---|---|---|
| gilligan_blackhole | v1 | silence de queue 1.15 s ; dynamique très large (LRA 20 LU) |
| gilligan_blackhole | v2 | dynamique très large (LRA 20 LU) |
| music_blackhole_jello | v1 | silence de queue 1.25 s |
| music_blackhole_jello | v2 | silence de queue 2.52 s |
| gilligan_transition | v1 | silence de queue 1.82 s |
| gilligan_transition | v2 | silence de queue 2.97 s |
| gilligan_jello | v1 | quasi mono (side/mid -29 dB) |
| gilligan_jello | v2 | quasi mono (side/mid -23 dB) |
| music_block_wipe | v1 | silence de queue 1.03 s |
| music_block_wipe | v2 | silence de queue 1.37 s |
| music_globe_space | v1 | silence de queue 2.56 s |
| music_globe_space | v2 | silence de queue 4.62 s |
| atmosphereWind | v1 | dynamique très large (LRA 17 LU) |
| music_island_arrival | v1 | silence de queue 0.74 s |
| oceanWaves | v1 | dynamique très large (LRA 19 LU) |
| music_camera_gags | v1 | silence de queue 2.55 s |
| music_camera_gags | v2 | silence de queue 2.73 s |
| gilligan_bonk | v1 | quasi mono (side/mid -31 dB) |
| gilligan_bonk | v2 | quasi mono (side/mid -34 dB) |
| glassCrack | v1 | quasi mono (side/mid -24 dB) |
| glassCrack | v2 | quasi mono (side/mid -24 dB) |
| featherPuff | v1 | quasi mono (side/mid -25 dB) |
| featherPuff | v2 | quasi mono (side/mid -25 dB) |
| dizzyTweet | v1 | quasi mono (side/mid -26 dB) |
| pigeonSlide | v1 | quasi mono (side/mid -32 dB) |
| pigeonSlide | v2 | quasi mono (side/mid -28 dB) |
| pigeonFall | v1 | quasi mono (side/mid -37 dB) |
| pigeonFall | v2 | quasi mono (side/mid -29 dB) |
| punkEnter | v1 | quasi mono (side/mid -22 dB) |
| punkEnter | v2 | quasi mono (side/mid -20 dB) |
| gilligan_sparkle | v1 | quasi mono (side/mid -20 dB) |
| lensRepaired | v1 | quasi mono (side/mid -24 dB) |
| whoosh | v1 | quasi mono (side/mid -32 dB) |
| whoosh | v2 | quasi mono (side/mid -37 dB) |
| drumHit1 | v1 | quasi mono (side/mid -33 dB) |
| drumHit1 | v2 | quasi mono (side/mid -32 dB) |
| drumHit2 | v1 | quasi mono (side/mid -35 dB) |
| drumHit2 | v2 | quasi mono (side/mid -34 dB) |
| gilligan_percussion | v2 | quasi mono (side/mid -36 dB) |
| drumCrash | v1 | quasi mono (side/mid -25 dB) |
| drumCrash | v2 | quasi mono (side/mid -26 dB) |
| gilliganYelp | v1 | quasi mono (side/mid -28 dB) |
| gilliganYelp | v2 | quasi mono (side/mid -30 dB) |
| cameraGrab | v1 | quasi mono (side/mid -22 dB) |
| cameraGrab | v2 | quasi mono (side/mid -26 dB) |
| music_beach | v1 | silence de queue 2.37 s |
| music_beach | v2 | silence de queue 1.97 s |
| music_seisme | v1 | silence de queue 0.96 s |
| music_seisme | v2 | silence de queue 1.64 s |
| earthquakeRumble | v2 | dynamique très large (LRA 23 LU) |
| tectonicCrack | v1 | quasi mono (side/mid -22 dB) ; dynamique très large (LRA 20 LU) |
| tectonicCrack | v2 | dynamique très large (LRA 20 LU) |
| volcanoEruption | v1 | silence de queue 1.38 s ; quasi mono (side/mid -30 dB) ; dynamique très large (LRA 25 LU) |
| volcanoEruption | v2 | silence de queue 1.24 s ; quasi mono (side/mid -22 dB) ; dynamique très large (LRA 22 LU) |
| islandSinking | v1 | quasi mono (side/mid -23 dB) |
| music_radeau_sam | v1 | silence de queue 0.84 s |
| music_radeau_sam | v2 | silence de queue 0.96 s |
| samRaftStretch | v1 | quasi mono (side/mid -32 dB) |
| music_raft_360 | v1 | silence de queue 4.59 s |
| music_raft_360 | v2 | silence de queue 1.16 s |
| music_debarquement | v1 | silence de queue 1.92 s |
| music_debarquement | v2 | silence de queue 2.20 s |
| landing | v1 | quasi mono (side/mid -30 dB) |
| landing | v2 | quasi mono (side/mid -35 dB) |
| music_retour_toucan | v1 | silence de queue 1.71 s |
| music_retour_toucan | v2 | silence de queue 2.60 s |
| samToToucan | v1 | dynamique très large (LRA 20 LU) |
| samToToucan | v2 | dynamique très large (LRA 20 LU) |
| buttThump | v1 | quasi mono (side/mid -24 dB) |
| cameraDrop | v1 | quasi mono (side/mid -36 dB) |
| cameraDrop | v2 | quasi mono (side/mid -35 dB) |
| sandThud | v1 | quasi mono (side/mid -23 dB) |

## Toutes les mesures

| Scène | Élément | V | Durée s | LUFS | LRA | dBTP | Tête s | Queue s | Stéréo (side/mid dB, corr) | Centroïde Hz | Coupure kHz | Graves/Méd/Aigus % | Boucle (saut ×, ΔdB) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 01-trou-noir-jello | gilligan_blackhole | v1 | 3.00 | -17.2 | 20.0 | -3.4 | 0.00 | 1.15 | stéréo (-6, 0.60) | 61 | 18.1 | 100/0/0 | — |
| 01-trou-noir-jello | gilligan_blackhole | v2 | 3.00 | -17.2 | 20.0 | -7.5 | 0.00 | 0.55 | stéréo (-1, 0.06) | 44 | 1.8 | 100/0/0 | — |
| 01-trou-noir-jello | music_blackhole_jello | v1 | 10.06 | -15.9 | 6.4 | -4.7 | 0.38 | 1.25 | stéréo (-2, 0.17) | 706 | 18.7 | 42/51/7 | — |
| 01-trou-noir-jello | music_blackhole_jello | v2 | 10.03 | -16.1 | 10.8 | -4.7 | 0.44 | 2.52 | stéréo (-3, 0.30) | 593 | 16.0 | 44/50/6 | — |
| 01-trou-noir-jello | gilligan_transition | v1 | 8.07 | -16.2 | 12.1 | -2.7 | 0.02 | 1.82 | stéréo (-5, 0.51) | 428 | 18.4 | 69/27/4 | — |
| 01-trou-noir-jello | gilligan_transition | v2 | 8.02 | -16.1 | 22.4 | -3.6 | 0.01 | 2.97 | stéréo (-7, 0.65) | 419 | 18.7 | 75/23/2 | — |
| 01-trou-noir-jello | gilligan_jello | v1 | 1.48 | -22.5 | 0.0 | -1.3 | 0.00 | 0.15 | quasi mono (-29, 1.00) | 3958 | 18.8 | 0/12/88 | — |
| 01-trou-noir-jello | gilligan_jello | v2 | 1.48 | -20.7 | 0.0 | -1.3 | 0.00 | 0.20 | quasi mono (-23, 0.99) | 1551 | 18.6 | 0/76/24 | — |
| 02-pets-flaque | gilligan_fart_big | v1 | 1.76 | -15.2 | 0.0 | -5.1 | 0.00 | 0.17 | stéréo (-15, 0.95) | 548 | 18.8 | 18/80/2 | — |
| 02-pets-flaque | gilligan_fart_big | v2 | 1.76 | -15.2 | 0.0 | -4.7 | 0.00 | 0.39 | stéréo (-13, 0.93) | 456 | 18.6 | 19/80/2 | — |
| 02-pets-flaque | gilligan_fart_small | v1 | 0.60 | -16.2 | 0.0 | -1.2 | 0.00 | 0.04 | stéréo (-15, 0.94) | 2371 | 18.4 | 8/34/58 | — |
| 02-pets-flaque | gilligan_fart_small | v2 | 0.60 | -16.3 | 0.0 | -7.6 | 0.00 | 0.04 | stéréo (-19, 0.98) | 5228 | 18.9 | 2/16/83 | — |
| 03-fondu-blocs | music_block_wipe | v1 | 10.03 | -16.2 | 2.3 | -2.2 | 0.02 | 1.03 | stéréo (-12, 0.88) | 345 | 18.6 | 85/10/5 | — |
| 03-fondu-blocs | music_block_wipe | v2 | 10.06 | -17.1 | 4.4 | -1.3 | 0.02 | 1.37 | stéréo (-14, 0.92) | 276 | 18.5 | 85/14/2 | — |
| 04-globe-espace | music_globe_space | v1 | 24.01 | -16.2 | 16.4 | -3.1 | 0.41 | 2.56 | stéréo (-1, 0.14) | 408 | 14.2 | 40/59/1 | — |
| 04-globe-espace | music_globe_space | v2 | 24.06 | -16.2 | 9.8 | -4.2 | 0.04 | 4.62 | stéréo (-2, 0.28) | 607 | 16.9 | 23/75/2 | — |
| 04-globe-espace | atmosphereWind | v1 | 9.65 | -23.0 | 17.2 | -9.8 | 0.00 | 0.00 | stéréo (-8, 0.81) | 633 | 15.6 | 6/94/0 | ×0.0, 1.8 |
| 04-globe-espace | atmosphereWind | v2 | 9.65 | -26.4 | 12.1 | -1.2 | 0.00 | 0.00 | stéréo (-7, 0.65) | 552 | 16.0 | 19/81/0 | ×0.4, 4.7 |
| 05-arrivee-ile | music_island_arrival | v1 | 12.02 | -16.0 | 12.4 | -2.8 | 0.01 | 0.74 | stéréo (-7, 0.66) | 456 | 18.5 | 32/67/1 | — |
| 05-arrivee-ile | music_island_arrival | v2 | 12.02 | -16.2 | 0.7 | -3.4 | 0.02 | 0.42 | stéréo (-10, 0.81) | 574 | 18.7 | 14/84/2 | — |
| 05-arrivee-ile | oceanWaves | v1 | 11.65 | -20.3 | 19.0 | -9.2 | 0.00 | 0.00 | stéréo (-7, 0.69) | 2606 | 18.9 | 1/51/48 | ×0.1, 1.0 |
| 05-arrivee-ile | oceanWaves | v2 | 11.65 | -22.6 | 15.0 | -8.3 | 0.00 | 0.00 | stéréo (-8, 0.71) | 1952 | 18.7 | 5/62/33 | ×0.1, 1.6 |
| 05-arrivee-ile | waterfall | v1 | 7.65 | -21.2 | 0.1 | -12.2 | 0.00 | 0.00 | quasi mono (-23, 0.99) | 5250 | 18.5 | 2/22/75 | ×0.7, 0.7 |
| 05-arrivee-ile | waterfall | v2 | 7.65 | -21.3 | 0.1 | -12.6 | 0.00 | 0.00 | stéréo (-4, 0.43) | 4579 | 18.9 | 4/32/64 | ×0.9, 1.0 |
| 05-arrivee-ile | rotorStart | v1 | 5.65 | -19.5 | 1.6 | -7.8 | 0.00 | 0.00 | stéréo (-17, 0.96) | 172 | 8.8 | 93/7/0 | ×0.1, 0.8 |
| 05-arrivee-ile | rotorStart | v2 | 5.65 | -19.6 | 1.7 | -6.3 | 0.00 | 0.00 | stéréo (-14, 0.94) | 88 | 6.0 | 98/2/0 | ×0.7, 0.3 |
| 05-arrivee-ile | windGust | v1 | 2.00 | -20.6 | 0.0 | -5.8 | 0.00 | 0.04 | stéréo (-4, 0.47) | 826 | 16.7 | 90/0/10 | — |
| 05-arrivee-ile | windGust | v2 | 2.00 | -20.7 | 0.0 | -4.0 | 0.00 | 0.04 | stéréo (-3, 0.41) | 2611 | 18.7 | 66/8/26 | — |
| 06-gags-camera | music_camera_gags | v1 | 12.02 | -16.2 | 3.5 | -1.5 | 0.02 | 2.55 | stéréo (-4, 0.43) | 571 | 18.7 | 14/84/2 | — |
| 06-gags-camera | music_camera_gags | v2 | 12.02 | -16.1 | 5.8 | -2.1 | 0.02 | 2.73 | stéréo (-5, 0.53) | 394 | 17.8 | 41/59/0 | — |
| 06-gags-camera | pigeonFlap | v1 | 1.20 | -22.2 | 0.0 | -1.4 | 0.00 | 0.53 | stéréo (-12, 0.89) | 660 | 16.4 | 29/67/4 | — |
| 06-gags-camera | pigeonFlap | v2 | 1.20 | -19.9 | 0.0 | -1.4 | 0.00 | 0.28 | stéréo (-18, 0.97) | 716 | 18.7 | 26/71/2 | — |
| 06-gags-camera | bonk | v1 | 0.80 | -26.6 | 0.0 | -1.3 | 0.00 | 0.03 | stéréo (-10, 0.82) | 1332 | 18.6 | 4/79/17 | — |
| 06-gags-camera | bonk | v2 | 0.80 | -19.8 | 0.0 | -1.5 | 0.00 | 0.06 | stéréo (-2, 0.19) | 1525 | 18.7 | 13/68/20 | — |
| 06-gags-camera | gilligan_bonk | v1 | 0.80 | -20.6 | 0.0 | -1.2 | 0.00 | 0.03 | quasi mono (-31, 1.00) | 836 | 7.1 | 0/98/2 | — |
| 06-gags-camera | gilligan_bonk | v2 | 0.80 | -17.3 | 0.0 | -2.4 | 0.00 | 0.01 | quasi mono (-34, 1.00) | 783 | 4.7 | 0/100/0 | — |
| 06-gags-camera | glassCrack | v1 | 1.00 | -18.3 | 0.0 | -2.8 | 0.01 | 0.06 | quasi mono (-24, 0.99) | 7487 | 18.9 | 0/8/92 | — |
| 06-gags-camera | glassCrack | v2 | 1.00 | -19.4 | 0.0 | -1.3 | 0.00 | 0.12 | quasi mono (-24, 0.99) | 8728 | 18.9 | 0/3/97 | — |
| 06-gags-camera | featherPuff | v1 | 1.00 | -22.1 | 0.0 | -8.5 | 0.00 | 0.04 | quasi mono (-25, 0.99) | 2503 | 16.5 | 59/17/24 | — |
| 06-gags-camera | featherPuff | v2 | 1.00 | -22.3 | 0.0 | -10.1 | 0.00 | 0.04 | quasi mono (-25, 0.99) | 8566 | 18.9 | 11/5/85 | — |
| 06-gags-camera | dizzyTweet | v1 | 1.48 | -20.2 | 0.0 | -13.0 | 0.00 | 0.18 | quasi mono (-26, 1.00) | 5061 | 18.6 | 0/0/100 | — |
| 06-gags-camera | dizzyTweet | v2 | 1.48 | -20.2 | 0.0 | -10.0 | 0.00 | 0.28 | stéréo (-13, 0.90) | 4261 | 12.7 | 0/0/100 | — |
| 06-gags-camera | pigeonSlide | v1 | 1.48 | -19.2 | 0.0 | -11.2 | 0.00 | 0.11 | quasi mono (-32, 1.00) | 468 | 14.0 | 0/100/0 | — |
| 06-gags-camera | pigeonSlide | v2 | 1.48 | -19.2 | 0.0 | -10.8 | 0.00 | 0.09 | quasi mono (-28, 1.00) | 440 | 16.0 | 2/98/0 | — |
| 06-gags-camera | pigeonFall | v1 | 1.20 | -19.2 | 0.0 | -9.2 | 0.00 | 0.00 | quasi mono (-37, 1.00) | 1152 | 6.0 | 0/100/0 | — |
| 06-gags-camera | pigeonFall | v2 | 1.20 | -21.0 | 0.0 | -1.4 | 0.00 | 0.00 | quasi mono (-29, 1.00) | 1234 | 16.0 | 25/42/34 | — |
| 06-gags-camera | punkEnter | v1 | 1.20 | -20.3 | 0.0 | -1.2 | 0.00 | 0.15 | quasi mono (-22, 0.99) | 349 | 18.2 | 94/3/3 | — |
| 06-gags-camera | punkEnter | v2 | 1.20 | -18.8 | 0.0 | -1.5 | 0.00 | 0.13 | quasi mono (-20, 0.98) | 11678 | 19.0 | 4/0/96 | — |
| 06-gags-camera | squeegeeSqueak | v1 | 1.20 | -18.2 | 0.0 | -9.8 | 0.00 | 0.08 | stéréo (-5, 0.57) | 305 | 16.0 | 38/62/0 | — |
| 06-gags-camera | squeegeeSqueak | v2 | 1.20 | -18.2 | 0.0 | -10.8 | 0.00 | 0.09 | stéréo (-8, 0.72) | 247 | 18.1 | 80/19/0 | — |
| 06-gags-camera | gilligan_squeegee | v1 | 1.48 | -18.2 | 0.0 | -10.0 | 0.00 | 0.05 | stéréo (-6, 0.67) | 288 | 13.4 | 40/60/0 | — |
| 06-gags-camera | gilligan_squeegee | v2 | 1.48 | -18.2 | 0.0 | -11.2 | 0.00 | 0.11 | stéréo (-10, 0.84) | 349 | 17.8 | 25/75/0 | — |
| 06-gags-camera | wandSparkle | v1 | 1.48 | -20.4 | 0.0 | -8.2 | 0.00 | 0.43 | stéréo (-0, 0.06) | 10999 | 18.9 | 0/0/99 | — |
| 06-gags-camera | wandSparkle | v2 | 1.48 | -20.4 | 0.0 | -8.9 | 0.00 | 0.51 | stéréo (-5, 0.52) | 9644 | 18.6 | 0/0/100 | — |
| 06-gags-camera | gilligan_sparkle | v1 | 1.48 | -20.2 | 0.0 | -5.8 | 0.00 | 0.51 | quasi mono (-20, 0.99) | 7843 | 18.2 | 0/2/98 | — |
| 06-gags-camera | gilligan_sparkle | v2 | 1.48 | -20.2 | 0.0 | -10.4 | 0.00 | 0.29 | stéréo (-19, 0.98) | 5560 | 17.2 | 0/0/100 | — |
| 06-gags-camera | lensRepaired | v1 | 1.20 | -19.3 | 0.0 | -8.1 | 0.08 | 0.05 | quasi mono (-24, 0.99) | 9376 | 18.8 | 0/0/100 | — |
| 06-gags-camera | lensRepaired | v2 | 1.20 | -19.4 | 0.0 | -4.3 | 0.00 | 0.13 | stéréo (0, -0.04) | 8594 | 18.6 | 0/0/100 | — |
| 06-gags-camera | whoosh | v1 | 1.00 | -18.3 | 0.0 | -8.1 | 0.00 | 0.31 | quasi mono (-32, 1.00) | 110 | 18.0 | 94/6/0 | — |
| 06-gags-camera | whoosh | v2 | 1.00 | -18.2 | 0.0 | -7.1 | 0.00 | 0.21 | quasi mono (-37, 1.00) | 166 | 18.6 | 90/9/1 | — |
| 06-gags-camera | gilligan_whoosh | v1 | 1.00 | -21.7 | 0.0 | -1.3 | 0.00 | 0.40 | stéréo (-1, 0.10) | 60 | 16.4 | 93/7/0 | — |
| 06-gags-camera | gilligan_whoosh | v2 | 1.00 | -18.3 | 0.0 | -5.4 | 0.08 | 0.35 | stéréo (-6, 0.69) | 668 | 16.8 | 42/58/0 | — |
| 06-gags-camera | drumHit0 | v1 | 0.80 | -17.3 | 0.0 | -2.0 | 0.00 | 0.00 | stéréo (7, -0.86) | 209 | 9.0 | 98/2/0 | — |
| 06-gags-camera | drumHit0 | v2 | 0.80 | -18.0 | 0.0 | -1.3 | 0.00 | 0.16 | stéréo (-6, 0.84) | 203 | 5.8 | 100/0/0 | — |
| 06-gags-camera | drumHit1 | v1 | 0.60 | -20.5 | 0.0 | -1.3 | 0.00 | 0.24 | quasi mono (-33, 1.00) | 375 | 7.0 | 3/97/0 | — |
| 06-gags-camera | drumHit1 | v2 | 0.60 | -20.3 | 0.0 | -1.3 | 0.00 | 0.00 | quasi mono (-32, 1.00) | 311 | 9.0 | 1/99/0 | — |
| 06-gags-camera | drumHit2 | v1 | 0.60 | -17.2 | 0.0 | -1.9 | 0.00 | 0.00 | quasi mono (-35, 1.00) | 382 | 9.4 | 0/100/0 | — |
| 06-gags-camera | drumHit2 | v2 | 0.60 | -17.3 | 0.0 | -2.2 | 0.00 | 0.00 | quasi mono (-34, 1.00) | 410 | 9.0 | 0/100/0 | — |
| 06-gags-camera | drumHit3 | v1 | 0.80 | -18.0 | 0.0 | -2.8 | 0.00 | 0.00 | stéréo (-7, 0.66) | 118 | 18.6 | 91/8/0 | — |
| 06-gags-camera | drumHit3 | v2 | 0.80 | -17.2 | 0.0 | -2.8 | 0.00 | 0.00 | stéréo (-7, 0.70) | 117 | 18.7 | 99/1/0 | — |
| 06-gags-camera | gilligan_percussion | v1 | 1.20 | -17.2 | 0.0 | -4.9 | 0.00 | 0.00 | stéréo (5, -0.57) | 97 | 9.4 | 100/0/0 | — |
| 06-gags-camera | gilligan_percussion | v2 | 1.20 | -17.2 | 0.0 | -5.3 | 0.00 | 0.00 | quasi mono (-36, 1.00) | 94 | 9.0 | 100/0/0 | — |
| 06-gags-camera | drumCrash | v1 | 2.00 | -17.2 | 0.0 | -6.9 | 0.00 | 0.05 | quasi mono (-25, 0.99) | 2057 | 17.4 | 64/3/33 | — |
| 06-gags-camera | drumCrash | v2 | 2.00 | -17.2 | 0.0 | -6.4 | 0.00 | 0.12 | quasi mono (-26, 0.99) | 4582 | 18.6 | 12/3/85 | — |
| 06-gags-camera | gilliganYelp | v1 | 1.00 | -17.2 | 0.0 | -10.8 | 0.00 | 0.16 | quasi mono (-28, 1.00) | 1254 | 18.6 | 0/91/9 | — |
| 06-gags-camera | gilliganYelp | v2 | 1.00 | -17.2 | 0.0 | -11.9 | 0.00 | 0.12 | quasi mono (-30, 1.00) | 1202 | 18.6 | 0/91/9 | — |
| 06-gags-camera | cameraGrab | v1 | 0.80 | -24.6 | 0.0 | -1.2 | 0.00 | 0.03 | quasi mono (-22, 0.99) | 7677 | 18.9 | 2/1/97 | — |
| 06-gags-camera | cameraGrab | v2 | 0.80 | -29.3 | 0.0 | -1.4 | 0.00 | 0.07 | quasi mono (-26, 0.99) | 8000 | 18.9 | 1/4/95 | — |
| 07-plage | music_beach | v1 | 8.02 | -16.0 | 10.2 | -2.9 | 0.02 | 2.37 | stéréo (-16, 0.95) | 191 | 18.6 | 74/26/1 | — |
| 07-plage | music_beach | v2 | 8.07 | -17.4 | 22.1 | -1.2 | 0.02 | 1.97 | stéréo (-8, 0.72) | 277 | 18.6 | 61/38/1 | — |
| 08-seisme-engloutissement | music_seisme | v1 | 16.07 | -16.2 | 8.1 | -3.5 | 0.22 | 0.96 | stéréo (-2, 0.27) | 461 | 18.6 | 61/35/4 | — |
| 08-seisme-engloutissement | music_seisme | v2 | 16.01 | -16.2 | 7.5 | -3.3 | 0.40 | 1.64 | stéréo (-2, 0.28) | 645 | 18.6 | 49/44/6 | — |
| 08-seisme-engloutissement | earthquakeRumble | v1 | 7.65 | -20.5 | 14.5 | -1.3 | 0.00 | 0.00 | stéréo (-19, 0.98) | 46 | 0.8 | 100/0/0 | ×0.1, 0.6 |
| 08-seisme-engloutissement | earthquakeRumble | v2 | 7.65 | -18.6 | 22.7 | -6.2 | 0.00 | 0.00 | quasi mono (-29, 1.00) | 67 | 0.9 | 100/0/0 | ×0.2, 1.2 |
| 08-seisme-engloutissement | tectonicCrack | v1 | 3.00 | -17.2 | 20.0 | -3.2 | 0.00 | 0.29 | quasi mono (-22, 0.99) | 93 | 18.0 | 99/1/0 | — |
| 08-seisme-engloutissement | tectonicCrack | v2 | 3.00 | -17.3 | 20.0 | -2.0 | 0.45 | 0.52 | stéréo (-17, 0.96) | 56 | 2.6 | 96/4/0 | — |
| 08-seisme-engloutissement | volcanoEruption | v1 | 6.00 | -16.0 | 24.8 | -8.4 | 0.00 | 1.38 | quasi mono (-30, 1.00) | 84 | 5.4 | 95/5/0 | — |
| 08-seisme-engloutissement | volcanoEruption | v2 | 6.00 | -16.2 | 22.4 | -3.3 | 0.00 | 1.24 | quasi mono (-22, 0.99) | 100 | 7.5 | 94/5/0 | — |
| 08-seisme-engloutissement | volcanoRumble | v1 | 9.65 | -19.2 | 1.6 | -5.2 | 0.00 | 0.00 | quasi mono (-25, 0.99) | 49 | 1.0 | 100/0/0 | ×0.9, 2.7 |
| 08-seisme-engloutissement | volcanoRumble | v2 | 9.65 | -19.3 | 3.0 | -1.6 | 0.00 | 0.00 | stéréo (-16, 0.95) | 80 | 1.4 | 98/2/0 | ×0.9, 0.3 |
| 08-seisme-engloutissement | islandSinking | v1 | 6.00 | -18.1 | 3.1 | -2.6 | 0.12 | 0.49 | quasi mono (-23, 0.99) | 298 | 15.9 | 66/33/1 | — |
| 08-seisme-engloutissement | islandSinking | v2 | 6.00 | -17.5 | 7.1 | -3.8 | 0.01 | 0.12 | stéréo (-9, 0.81) | 277 | 17.5 | 62/38/0 | — |
| 09-radeau-sam | music_radeau_sam | v1 | 12.07 | -16.2 | 16.8 | -5.4 | 0.42 | 0.84 | stéréo (-3, 0.30) | 632 | 18.7 | 45/50/5 | — |
| 09-radeau-sam | music_radeau_sam | v2 | 12.02 | -16.0 | 9.4 | -4.8 | 0.03 | 0.96 | stéréo (-3, 0.37) | 521 | 18.5 | 53/42/5 | — |
| 09-radeau-sam | samRaftStretch | v1 | 2.00 | -17.3 | 0.0 | -1.2 | 0.00 | 0.12 | quasi mono (-32, 1.00) | 1733 | 18.8 | 16/53/30 | — |
| 09-radeau-sam | samRaftStretch | v2 | 2.00 | -17.2 | 0.0 | -2.2 | 0.00 | 0.09 | stéréo (-13, 0.93) | 1310 | 18.8 | 37/42/21 | — |
| 10-orbite-360-radeau | music_raft_360 | v1 | 12.02 | -16.2 | 17.5 | -4.5 | 0.01 | 4.59 | stéréo (-7, 0.65) | 647 | 18.6 | 32/64/4 | — |
| 10-orbite-360-radeau | music_raft_360 | v2 | 12.02 | -16.2 | 5.0 | -4.8 | 0.02 | 1.16 | stéréo (-3, 0.37) | 813 | 18.6 | 23/70/8 | — |
| 11-debarquement | music_debarquement | v1 | 10.06 | -16.1 | 17.3 | -4.2 | 0.03 | 1.92 | stéréo (-2, 0.21) | 264 | 13.5 | 66/33/0 | — |
| 11-debarquement | music_debarquement | v2 | 10.03 | -16.2 | 16.9 | -5.1 | 0.03 | 2.20 | stéréo (-9, 0.77) | 288 | 14.6 | 36/64/0 | — |
| 11-debarquement | landing | v1 | 2.00 | -19.2 | 0.0 | -3.4 | 0.06 | 0.25 | quasi mono (-30, 1.00) | 1211 | 17.1 | 41/43/16 | — |
| 11-debarquement | landing | v2 | 2.00 | -21.7 | 0.0 | -1.3 | 0.00 | 0.11 | quasi mono (-35, 1.00) | 474 | 18.7 | 79/16/5 | — |
| 12-retour-toucan | music_retour_toucan | v1 | 10.03 | -16.2 | 13.9 | -1.9 | 0.04 | 1.71 | stéréo (-4, 0.43) | 671 | 18.7 | 12/87/1 | — |
| 12-retour-toucan | music_retour_toucan | v2 | 10.03 | -16.2 | 11.3 | -1.8 | 0.03 | 2.60 | stéréo (-3, 0.32) | 469 | 18.5 | 38/62/1 | — |
| 12-retour-toucan | samToToucan | v1 | 3.00 | -17.8 | 20.0 | -7.4 | 0.00 | 0.27 | stéréo (-13, 0.91) | 1653 | 18.7 | 0/90/10 | — |
| 12-retour-toucan | samToToucan | v2 | 3.00 | -18.1 | 20.0 | -9.0 | 0.00 | 0.11 | stéréo (-11, 0.84) | 3304 | 18.8 | 0/32/67 | — |
| 13-coup-de-fesses-grille | music_coup_de_fesses | v1 | 14.05 | -16.0 | 8.3 | -2.1 | 0.02 | 0.43 | stéréo (-8, 0.71) | 556 | 18.6 | 66/34/1 | — |
| 13-coup-de-fesses-grille | music_coup_de_fesses | v2 | 14.03 | -16.0 | 13.7 | -3.0 | 0.01 | 0.45 | stéréo (-10, 0.83) | 430 | 18.7 | 64/34/2 | — |
| 13-coup-de-fesses-grille | cameraButtKick | v1 | 1.48 | -19.0 | 0.0 | -0.3 | 0.00 | 0.26 | stéréo (-13, 0.90) | 2918 | 18.8 | 10/43/47 | — |
| 13-coup-de-fesses-grille | cameraButtKick | v2 | 1.48 | -16.4 | 0.0 | -2.7 | 0.00 | 0.31 | stéréo (-0, 0.02) | 3248 | 18.8 | 3/55/42 | — |
| 13-coup-de-fesses-grille | buttThump | v1 | 1.00 | -17.3 | 0.0 | -8.7 | 0.00 | 0.03 | quasi mono (-24, 0.99) | 8087 | 19.0 | 0/8/92 | — |
| 13-coup-de-fesses-grille | buttThump | v2 | 1.00 | -19.0 | 0.0 | -1.1 | 0.00 | 0.46 | stéréo (-11, 0.87) | 243 | 18.1 | 92/7/1 | — |
| 13-coup-de-fesses-grille | cameraDrop | v1 | 1.20 | -18.3 | 0.0 | -3.5 | 0.00 | 0.02 | quasi mono (-36, 1.00) | 142 | 2.0 | 85/15/0 | — |
| 13-coup-de-fesses-grille | cameraDrop | v2 | 1.20 | -18.2 | 0.0 | -5.4 | 0.00 | 0.02 | quasi mono (-35, 1.00) | 392 | 6.0 | 23/77/0 | — |
| 13-coup-de-fesses-grille | sandThud | v1 | 1.00 | -18.4 | 0.0 | -7.9 | 0.00 | 0.11 | quasi mono (-23, 0.99) | 5913 | 18.9 | 0/12/88 | — |
| 13-coup-de-fesses-grille | sandThud | v2 | 1.00 | -18.4 | 0.0 | -7.9 | 0.00 | 0.09 | stéréo (-4, 0.43) | 5636 | 15.9 | 0/20/79 | — |
| 13-coup-de-fesses-grille | gilligan_sand | v1 | 1.20 | -19.4 | 0.0 | -8.6 | 0.00 | 0.14 | stéréo (-3, 0.33) | 2991 | 16.4 | 5/45/50 | — |
| 13-coup-de-fesses-grille | gilligan_sand | v2 | 1.20 | -19.4 | 0.0 | -8.3 | 0.00 | 0.01 | stéréo (-1, 0.16) | 3017 | 18.6 | 30/25/45 | — |
| 13-coup-de-fesses-grille | tropicalLoop | v1 | 15.72 | -16.2 | 1.4 | -2.9 | 0.00 | 0.00 | stéréo (-13, 0.91) | 374 | 18.6 | 50/49/1 | ×0.1, 1.8 |
| 13-coup-de-fesses-grille | tropicalLoop | v2 | 15.72 | -16.1 | 1.5 | -1.3 | 0.00 | 0.00 | stéréo (-9, 0.79) | 321 | 18.7 | 47/53/0 | ×0.2, 2.5 |

## Proposition d'égalisation de loudness (NON appliquée)

Gain vers la cible de la catégorie ; quand le true peak empêche d'y arriver, la colonne « limiteur » indique de combien de dB il faudrait limiter (limiteur true peak −1 dBTP, attaque courte) pour atteindre la cible. Alternative sans limiteur : appliquer seulement le « gain possible ».

| Élément | V | Catégorie | LUFS | Cible | Gain voulu dB | Gain possible sans limiteur | Limiteur dB |
|---|---|---|---|---|---|---|---|
| gilligan_jello | v1 | son | -22.5 | -18 | +4.5 | +0.3 | 4.2 |
| gilligan_jello | v2 | son | -20.7 | -18 | +2.7 | +0.3 | 2.4 |
| gilligan_fart_big | v1 | son | -15.2 | -18 | -2.8 | -2.8 | 0.0 |
| gilligan_fart_big | v2 | son | -15.2 | -18 | -2.8 | -2.8 | 0.0 |
| gilligan_fart_small | v1 | son | -16.2 | -18 | -1.8 | -1.8 | 0.0 |
| gilligan_fart_small | v2 | son | -16.3 | -18 | -1.7 | -1.7 | 0.0 |
| music_block_wipe | v2 | musique | -17.1 | -16 | +1.1 | +0.3 | 0.8 |
| atmosphereWind | v1 | boucle | -23.0 | -22 | +1.0 | +1.0 | 0.0 |
| atmosphereWind | v2 | boucle | -26.4 | -22 | +4.4 | +0.2 | 4.2 |
| oceanWaves | v1 | boucle | -20.3 | -22 | -1.7 | -1.7 | 0.0 |
| rotorStart | v1 | boucle | -19.5 | -22 | -2.5 | -2.5 | 0.0 |
| rotorStart | v2 | boucle | -19.6 | -22 | -2.4 | -2.4 | 0.0 |
| windGust | v1 | son | -20.6 | -18 | +2.6 | +2.6 | 0.0 |
| windGust | v2 | son | -20.7 | -18 | +2.7 | +2.7 | 0.0 |
| pigeonFlap | v1 | son | -22.2 | -18 | +4.2 | +0.4 | 3.8 |
| pigeonFlap | v2 | son | -19.9 | -18 | +1.9 | +0.4 | 1.5 |
| bonk | v1 | son | -26.6 | -18 | +8.6 | +0.3 | 8.3 |
| bonk | v2 | son | -19.8 | -18 | +1.8 | +0.5 | 1.3 |
| gilligan_bonk | v1 | son | -20.6 | -18 | +2.6 | +0.2 | 2.4 |
| glassCrack | v2 | son | -19.4 | -18 | +1.4 | +0.3 | 1.1 |
| featherPuff | v1 | son | -22.1 | -18 | +4.1 | +4.1 | 0.0 |
| featherPuff | v2 | son | -22.3 | -18 | +4.3 | +4.3 | 0.0 |
| dizzyTweet | v1 | son | -20.2 | -18 | +2.2 | +2.2 | 0.0 |
| dizzyTweet | v2 | son | -20.2 | -18 | +2.2 | +2.2 | 0.0 |
| pigeonSlide | v1 | son | -19.2 | -18 | +1.2 | +1.2 | 0.0 |
| pigeonSlide | v2 | son | -19.2 | -18 | +1.2 | +1.2 | 0.0 |
| pigeonFall | v1 | son | -19.2 | -18 | +1.2 | +1.2 | 0.0 |
| pigeonFall | v2 | son | -21.0 | -18 | +3.0 | +0.4 | 2.6 |
| punkEnter | v1 | son | -20.3 | -18 | +2.3 | +0.2 | 2.1 |
| wandSparkle | v1 | son | -20.4 | -18 | +2.4 | +2.4 | 0.0 |
| wandSparkle | v2 | son | -20.4 | -18 | +2.4 | +2.4 | 0.0 |
| gilligan_sparkle | v1 | son | -20.2 | -18 | +2.2 | +2.2 | 0.0 |
| gilligan_sparkle | v2 | son | -20.2 | -18 | +2.2 | +2.2 | 0.0 |
| lensRepaired | v1 | son | -19.3 | -18 | +1.3 | +1.3 | 0.0 |
| lensRepaired | v2 | son | -19.4 | -18 | +1.4 | +1.4 | 0.0 |
| gilligan_whoosh | v1 | son | -21.7 | -18 | +3.7 | +0.3 | 3.4 |
| drumHit1 | v1 | son | -20.5 | -18 | +2.5 | +0.3 | 2.2 |
| drumHit1 | v2 | son | -20.3 | -18 | +2.3 | +0.3 | 2.0 |
| cameraGrab | v1 | son | -24.6 | -18 | +6.6 | +0.2 | 6.4 |
| cameraGrab | v2 | son | -29.3 | -18 | +11.3 | +0.4 | 10.9 |
| music_beach | v2 | musique | -17.4 | -16 | +1.4 | +0.2 | 1.2 |
| earthquakeRumble | v1 | boucle | -20.5 | -22 | -1.5 | -1.5 | 0.0 |
| earthquakeRumble | v2 | boucle | -18.6 | -22 | -3.4 | -3.4 | 0.0 |
| volcanoEruption | v1 | son | -16.0 | -18 | -2.0 | -2.0 | 0.0 |
| volcanoEruption | v2 | son | -16.2 | -18 | -1.8 | -1.8 | 0.0 |
| volcanoRumble | v1 | boucle | -19.2 | -22 | -2.8 | -2.8 | 0.0 |
| volcanoRumble | v2 | boucle | -19.3 | -22 | -2.7 | -2.7 | 0.0 |
| landing | v1 | son | -19.2 | -18 | +1.2 | +1.2 | 0.0 |
| landing | v2 | son | -21.7 | -18 | +3.7 | +0.3 | 3.4 |
| cameraButtKick | v1 | son | -19.0 | -18 | +1.0 | -0.7 | 1.7 |
| cameraButtKick | v2 | son | -16.4 | -18 | -1.6 | -1.6 | 0.0 |
| buttThump | v2 | son | -19.0 | -18 | +1.0 | +0.1 | 0.9 |
| gilligan_sand | v1 | son | -19.4 | -18 | +1.4 | +1.4 | 0.0 |
| gilligan_sand | v2 | son | -19.4 | -18 | +1.4 | +1.4 | 0.0 |

Commande type (exemple, non exécutée) : `ffmpeg -i in.mp3 -af "volume=+XdB,alimiter=limit=0.89:attack=1:release=50" -c:a libmp3lame -b:a 192k out.mp3`.

