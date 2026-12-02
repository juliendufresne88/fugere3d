# Correctif durée lentille : faire jouer tambours, ailes, sable et noir

Fichier : `correctif-duree-lentille.patch`. Il s'applique **après** `integration.patch` v3 :

```bash
cd ~/TetrisGilligan
patch --dry-run -p1 < contrib/camera-gags-3d/v3/correctif-duree-lentille.patch && patch -p1 < contrib/camera-gags-3d/v3/correctif-duree-lentille.patch
```

Le patch touche 2 fichiers. Il ajoute `Globe/LensWindow.swift` et remplace 1 ligne de `Globe/GilliganStory.swift` :
le temps lentille vient de `LensWindow.lensTime(story:)`. Les couches 2D et 3D lisent toutes deux `lensTime` et restent donc synchrones.

## Le problème

`StoryTimeline` (GilliganStory.swift) ne donne un temps lentille que pendant le vol stationnaire : histoire 10 → 20 s,
lentille 0 → 10 s. Le calendrier des gags (G3DSchedule et GagSchedule) dure 27 s, avec un trou de 9,35 à 20 s :
la séquence 2D d'origine y plaçait l'hélico, la plage, le 360° et le travelling, que l'histoire du globe a remplacés.
Tambours (20 s), ailes, sable et noir ne sont donc jamais atteints. Or ces 4 gags racontent la **fin** de l'histoire :
fête, coup de fesses, caméra dans le sable, fondu au noir. L'histoire joue déjà ces moments à 37,4, 54,2, 55,1 et 56 s.

## Option retenue (recommandée) : la lentille va jusqu'à la fin du dernier gag (27 s), calée sur l'histoire

C'est une variante de l'option A. Le temps lentille couvre les 27 s du calendrier, mais **en trois fenêtres placées sur les
moments de l'histoire qui leur correspondent**. Aucune durée ne change.

- **Durée de la lentille** : 27 s de calendrier, toutes jouées (10 + 3,05 + 3,95 = 17,0 s d'histoire avec lentille).
- **Vol stationnaire** : 10 s, inchangé (histoire 10 → 20 s). **Histoire** : 57 s, inchangée. Phases suivantes, sons et
  `globeNominal` (21 + 57 s) inchangés : aucun effet en cascade.

| fenêtre | histoire (s) | lentille (s) | phase du globe | ancrages |
|---|---|---|---|---|
| 1 | 10 → 20 | 0 → 10 | vol-stationnaire-gags | lentille = histoire − 10 (inchangé) |
| 2 | 37,4 → 42,55 | 20,0 → 23,05 | orbite-radeau | coup i de la fête (37,4 + 0,7 i, sons « fete-percussion ») = coup i des tambours |
| 3 | 53,35 → 57,0 | 23,05 → 27,0 | coup-de-fesses puis fondu-noir | coup de fesses 54,2 = impact 23,9 ; sable 55,1 = 25,75 ; fondu 56,0 = 26,0 ; fin 57 = 27 |

Entre deux ancrages, l'interpolation est linéaire. Hors des fenêtres, `lensTime` vaut nil comme aujourd'hui, et aucun gag n'est dessiné.

### Nouveau calendrier des 16 gags (temps lentille → temps d'histoire en jeu)

| gag | lentille | histoire | phase |
|---|---|---|---|
| pigeon | 0 → 4,0 | 10,0 → 14,0 | vol-stationnaire-gags |
| vitre | 0,9 → 8,4 | 10,9 → 18,4 | idem |
| plumes | 0,9 → 5,4 | 10,9 → 15,4 | idem |
| etoiles | 1,0 → 3,4 | 11,0 → 13,4 | idem |
| salete | 0,9 → 7,5 | 10,9 → 17,5 | idem |
| punk | 4,0 → 9,35 | 14,0 → 19,35 | idem |
| raclette | 4,8 → 6,8 | 14,8 → 16,8 | idem |
| baguette | 6,8 → 8,6 | 16,8 → 18,6 | idem |
| etincelles | 6,8 → 8,6 | 16,8 → 18,6 | idem |
| reflet | 8,4 → 9,0 | 18,4 → 19,0 | idem |
| vitesse | 8,6 → 9,2 | 18,6 → 19,2 | idem |
| flash | 0,9 → 1,05 | 10,9 → 11,05 | idem |
| **tambours** | 20,0 → 23,6 | **37,4 → 42,55**, puis 53,35 → 53,9 (fin de la secousse) | orbite-radeau (+ coup-de-fesses) |
| **ailes** | 23,05 → 25,45 | **53,35 → 54,95** | coup-de-fesses |
| **sable** | 25,75 → 27,0 | **55,1 → 57,0** | coup-de-fesses → fondu-noir |
| **noir** | 26,0 → 27,0 | **56,0 → 57,0** | fondu-noir |

### Sons et synchro

- **Aucun son ajouté ni déplacé.** Les sons de ces moments viennent déjà de l'histoire : `StoryTimeline.cues` et `sfx`.
  Le correctif ne fait qu'y caler les gags. Les 8 lueurs des tambours tombent exactement sur les 8 sons « fete-percussion ».
  L'impact des fesses tombe sur « camera-coup » (.bonk, 54,2), le sable sur « camera-sable » et sur la gerbe de sable
  (55,1), le noir sur « fondu » (56,0).
- Sons accrochés par Master-Bait :
  - `g3d_noir`, sur le crochet « fondu » (56,0), tombe maintenant **exactement au début du gag noir**.
  - `g3d_salete` est accroché à `cue.hook == "gag-lentille" && cue.fallback == .bonk`. Ce son ne se déclenche **toujours pas**
    dans le globe, ni avant ni après le correctif : les sons « gag-lentille » s'arrêtent à 10 s, et le .bonk de l'histoire
    porte le crochet « camera-coup ». Pour l'entendre au coup de fesses, il suffit d'élargir la condition à
    `cue.fallback == .bonk` (GilliganMode.swift, dans `onCue`). Cette ligne de Master-Bait n'est pas modifiée par le correctif.
  - Dans le repli 2D sans globe (`startGags`, séquence de 27 s), rien ne change.
- Écarts connus :
  - Le fracas des tambours (lentille 23,0, histoire 42,5) est visuel seulement : l'histoire n'a pas de son de fracas à cet instant.
  - La fin de la secousse des tambours (0,55 s) réapparaît au début de la fenêtre 3, pendant l'approche de Sam (53,35 → 53,9).
  - Vitesses : fenêtre 2 ralentie (de ×0,29 à ×0,86) ; de l'impact au sable, accélérée ×2,06 (1,85 s de gag en 0,9 s) ;
    du sable au noir, ralentie ×0,28 (0,25 s de gag en 0,9 s). Le reste est à ×1.
  - Avec `TG_GAGS3D_SONS=1` (sons v2, coupés par défaut), le module jouerait aussi ses propres sons de tambours, de coup et de sable,
    en plus de ceux de l'histoire : il faudrait le laisser coupé, ou retirer ces 4 gags de ses sons.

## Options non retenues

- **A littérale : allonger le vol stationnaire jusqu'à la fin du dernier gag.** La lentille durerait 27 s, la phase
  vol-stationnaire-gags 27 s (histoire 10 → 37 s) et l'histoire 74 s au lieu de 57 (+17 s).
  - Toutes les phases suivantes seraient décalées de +17 s : plage 37–40, séisme 40–54, orbite-radeau 54–60,
    débarquement 60–65, orbite-sam 65–70, coup-de-fesses 70–73, fondu 73–74.
  - `globeNominal` passerait de 78 à 95 s. Il faudrait aussi décaler chaque instant écrit en dur (cues, sfx, segments de caméra,
    GilliganStoryFX), qui sont nombreux.
  - Surtout, il y aurait 10,65 s de vol stationnaire **sans aucun gag** (lentille 9,35 → 20). Sable et noir passeraient au
    milieu de l'histoire, avant la plage, alors que l'histoire refait ensuite son propre coup de fesses, son sable et son fondu.
  - Même en resserrant le trou : 16,6 s de lentille, histoire 63,6 s, avec le même contresens.
- **B : resserrer les gags pour tenir dans les 10 s.** Il faudrait loger 16,35 s de gags (9,35 + 7,0, sans le trou) dans 10 s :
  soit tout accélérer ×1,64, ce qui casse la synchro avec les sons « gag-lentille » déjà calés (pigeon, vitre, punk…), soit retirer
  des gags. Le noir et le sable tomberaient aussi pendant le vol stationnaire.
