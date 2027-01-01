# API publique du cœur — `core/include/blocfugeur.h`

Contrat pour les clients macOS (Swift + Metal) et Windows (C++ / D3D11).
Le cœur est en C11. `make -C core shared` produit `build/libblocfugeur.so`,
`build/libblocfugeur.dylib` sur macOS, ou `build/blocfugeur.dll` si `OS` vaut
`Windows_NT` ou si `CC` contient `mingw`.
Un client de bureau inclut `blocfugeur.h` et lie cette bibliothèque.
Le client macOS compile encore les mêmes `.c` dans la cible SwiftPM `CBlocFugeur` :
mêmes symboles, même en-tête. Ne pas dupliquer les règles, les répliques ni la musique dans un client.

`BF_GAME_FULL` n'est défini que par `core/src/internal.h`. Les clients voient
`struct BfGame { unsigned _opaque; }` et ne lisent l'état que via `BfView` et les fonctions ci-dessous.

## Boucle

- `bf_game_create(seed)` / `bf_game_destroy`.
- `bf_game_tick(g, keys, dt_ms)` sur le fil principal. `keys` est un masque maintenu, pas un front.
  Le cœur convertit `dt_ms` en images NTSC (60,0988 Hz) et en traite au plus 6 par appel.
  Un pas de 16 ms peut valoir zéro image.
- `bf_audio_render` sur le même fil que `bf_game_tick`, puis `bf_audio_read` depuis le fil audio
  (tampon stéréo entrelacé, float).
- `bf_view` remplit un `BfView`. Les chaînes sont des littéraux stables, jamais NULL
  (`speech_text` vaut `""` s'il n'y a rien à dire).

`bf_build_id()` vaut `"bloc-fugere-3d-nes"`.

## Migration des sauvegardes

`bf_save_migrate_file` et `bf_save_migrate_dir` (`core/include/bf_save_migrate.h`)
copient un ancien fichier ou dossier vers le nouvel emplacement seulement si la
destination manque. Un fichier déjà présent n'est jamais écrasé. La source
n'est jamais supprimée. Le code de retour est uniforme : `0` = OK, toute autre
valeur = échec. Les clients vérifient ce code et ne posent le drapeau de
migration qu'en cas de succès, pour retenter au prochain lancement. Les
clients macOS, Linux et Windows appellent cette copie au démarrage, avant de
lire `options.txt`, `scores.txt`, `chantier.txt` ou les autres fichiers du
dossier utilisateur. Sous Windows, les chemins de migration sont en UTF-8 et
passent par les API W. `bf_fopen_utf8` et `bf_rename_utf8` (`bf_fs_utf8.h`)
ouvrent et renomment ces fichiers. Sous Windows natif, un chemin plus long
que `MAX_PATH` reçoit le préfixe `\\?\`.
Le script `windows/test-wine-unicode.sh` vérifie ces chemins sous Wine avec
un profil et un dossier d'exécutable accentués.

## Ce qui a disparu du jeu

Le cœur ignore `BF_KEY_HOLD`. `BF_KEY_HARD` (Espace en partie) lance une descente rapide style NES,
pas une chute instantanée. Les champs suivants de `BfView` restent à zéro
et ne doivent plus être dessinés comme des fonctions de jeu :

- `hold`, `hold_locked`
- `next1`, `next2` (un seul aperçu : `next0`, identifiant de pièce 1..7, ou 0 hors partie)
- `active_power`
- `banner_morph`, `banner_chain`, `banner_power`, `banner_power_t`
- `mode` (toujours 0). `BF_MODE_*` et `bf_mode_name` / `bf_mode_blurb` existent encore pour
  d'anciens textes, mais le menu ne propose plus de mode.

Pas de chute instantanée, pas de réserve, pas de deuxième ni de troisième aperçu,
pas de morphose, pas de pouvoir.

## Règles de jeu (NES Type A, déjà dans le cœur)

Les clients n'ont pas à les réimplémenter. À savoir pour l'affichage :

- Puits visible 10×20. `BF_ROWS` vaut 22, mais la logique joue sur 20 rangées.
  `y = 0` est le plancher. `bf_cell_origin` place le cube en `y = rangée * 1.05`.
- Sept pièces seulement : Barre, Carré, Té, Crochet gauche, Crochet droit, Esse, Zède.
- `next0` est la seule pièce suivante.
- Rotation sans décalage de mur ni de plancher : `BF_KEY_ROT_CW` (X) et `BF_KEY_ROT_CCW` (Z).
  La flèche haut ne tourne pas.
- Descente lente : `BF_KEY_SOFT`, une rangée toutes les 2 images (1/2 G constant, ou la gravité du niveau
  si elle est déjà plus rapide), +1 point par rangée, compté au verrou.
- Descente rapide : `BF_KEY_HARD`, même vitesse constante 1/2 G, sans accélération. Un appui lance la chute
  jusqu'au sol ; +1 point par rangée, compté au verrou. Pas de verrouillage instantané, pas de 2 points/case.
- DAS : déplacement immédiat, puis 16 images, puis toutes les 6. Le compteur survit au changement de pièce.
- Gravité en images : niveaux 0–8 = 48, 43, 38, 33, 28, 23, 18, 13, 8 ; 9 = 6 ; 10–12 = 5 ;
  13–15 = 4 ; 16–18 = 3 ; 19–28 = 2 ; 29+ = 1. `bf_gravity_frames(level)`.
- Score : 1/2/3/4 lignes = 40/100/300/1200 × (niveau + 1), plus les points de descente lente.
  Pas de plafond à 999999. Le bogue de score de la ROM au-delà du niveau 29 n'est pas reproduit.
- Niveau de départ 0–9 (`start_level`). Premier palier : `bf_first_level_lines`.
  Ensuite +1 niveau toutes les 10 lignes. Le niveau affiché peut être 0.
- Fin de partie quand la pièce suivante ne peut pas apparaître.
- ARE : approximation `10 + (hauteur * 8) / 19` bornée à 10..18, plus 20 images si des lignes ont été effacées.
  Ce n'est pas la table de la ROM.

## Touches — `BF_KEY_*`

Le masque est lu par `bf_game_tick`. Le cœur détecte les fronts.

| Bit | Rôle |
| --- | --- |
| `LEFT` / `RIGHT` | Déplacement. Au menu titre : niveau de départ 0–9, avec boucle. |
| `SOFT` (flèche bas) | Descente lente en partie. Au menu titre : style musical suivant. |
| `ROT_CW` | Rotation horaire. À mapper sur **X** seulement. |
| `ROT_CCW` | Rotation antihoraire. À mapper sur **Z**. |
| `HARD` (espace en partie) | Descente rapide style NES (1/2 G constant, jusqu'au sol, +1 pt/case au verrou). |
| `HOLD` | Ignoré. Ne pas le mapper (C ne fait rien). |
| `UP` | Ne tourne pas. Au menu titre : style musical précédent. |
| `PAUSE` | P : bascule pause / reprise, seulement depuis la partie ou la pause. |
| `BACK` | Échap : saute l'intro. Ne met pas en pause. |
| `OK` | Entrée : démarre l'intro, saute l'intro, ou revient au titre après la partie. |
| `QUITMENU` | Q depuis la pause : retour au titre. |

Espace ne démarre pas la partie. La flèche haut ne doit plus être branchée sur `ROT_CW`.
Le sélecteur visuel de style (souris, libellés) est à faire dans le client ;
le cœur réagit déjà à `BF_KEY_UP` et `BF_KEY_SOFT` sur l'écran titre.

## Phases

`BF_PHASE_TITLE`, `INTRO`, `PLAY`, `PAUSE`, `OVER`.

## Vue utile à l'interface

- `score`, `best`, `level`, `lines`, `start_level`
- `next0` : pièce suivante (1..7) en partie ou en pause, sinon 0
- `active_*`, `ghost_y`, `active_on` : pièce en chute. `bf_active_cells` / `bf_ghost_cells`
- `bf_board(g, x, y)` : 0 vide, sinon identifiant de pièce. `x` 0..9, `y` 0..19
- `speech_who`, `speech_text`, `speech_serial`, `speech_life`, `speech_face`, `speech_rate`
- `intro_character`, `intro_line`, `intro_zoom`, `intro_spin`, `pose`, `pose_t`
- `shake`, `flash`, `hue` (`hue` = `(level % 10) * 36`, teinte d'ambiance, pas un mode)
- `time_sec`

### Options, déjà dans la vue

Ne pas les stocker dans les bannières.

| Champ | Sens |
| --- | --- |
| `music_on` | 1 = musique audible |
| `voice_on` | 1 = les répliques sont exposées (`speech_who` passe à 0 si la voix est coupée) |
| `music_style` | Choix 0..13, ou **14 = aléatoire** |
| `music_playing` | Arrangement 0..13 réellement entendu, aperçu au survol compris |
| `volume` | 0..10 |
| `fullscreen` | 1 = le joueur a demandé le plein écran. Le client applique la fenêtre. |
| `hover_id` | Dernier identifiant passé à `bf_game_hover`, ou 0 |

`bf_game_read_options` / `bf_game_apply_options` et `bf_options_load` / `bf_options_save`
utilisent le fichier texte :

```
music 1
style 0
voice 1
volume 8
full 0
```

Défauts : musique oui, style 0 (Puce), voix oui, volume 8, fenêtré.
Le client choisit le chemin (par exemple le dossier utilisateur) et charge au démarrage,
sauve en quittant. Le cœur ne choisit pas de chemin.

## Souris — le cœur calcule, le client dessine

`bf_ui_hits(g, largeur, hauteur, out, cap)` remplit des `BfHit` en **pixels, origine en haut à gauche**,
dans l'espace du tampon de rendu (tenir compte du Retina / DPI avant d'appeler).
`y` augmente vers le bas. La fonction renvoie le nombre de rectangles.

Identifiants (`BF_HIT_*`) : `LEVEL0`..`LEVEL0+9`, `START` (20), `STYLE_PREV` (21), `STYLE_NEXT` (22),
`MUSIC` (23), `VOICE` (24), `VOL_DN` (25), `VOL_UP` (26), `FULL` (27), `RESUME` (28), `MENU` (29),
`REPLAY` (30), `PAUSE` (31).

- Clic : `bf_game_click(g, id)`. Le cœur change le niveau, le style, la musique, la voix, le volume,
  le drapeau plein écran, la pause, le menu, la reprise, la revanche.
- Survol : `bf_game_hover(g, id)` ou `BF_HIT_NONE`. Survoler style précédent, style suivant ou musique
  lance un aperçu audio de l'arrangement visé (`music_playing` le reflète).
- `BF_HIT_FULL` ne change pas la fenêtre : seulement `view.fullscreen`. Le client bascule l'OS.
- Le clavier de jeu reste prioritaire. La souris ne déplace pas les pièces.

Les rectangles sont une proposition de zones. Le client peut dessiner ses propres boutons
**aux mêmes coordonnées**, ou appeler `bf_game_click` avec l'identifiant s'il fait sa propre mise en page
et son propre test de survol. Ne pas réimplémenter la logique du clic.

## Couleurs et statistiques

- `bf_palette(level, piece, rgb)` : teinte 0..1, palette originale qui tourne toutes les 10 niveaux.
  `piece` 1..7. À utiliser pour les cubes et l'aperçu. `bf_piece_rgb` est l'ancienne entrée :
  elle ignore le pouvoir et renvoie toujours la palette du niveau 0.
- `bf_piece_stat(g, piece)` : nombre de fois où la pièce est apparue dans la partie.
- `bf_piece_name`, `bf_ui` : libellés français.

## Personnages

`bf_character_parts(who, pose, anim, local_t, expression, out, cap)` — le paramètre `expression` est obligatoire.

- `expression` 0 joie, 1 surprise, 2 clin d'œil, 3 grimace fière. `bf_face_count` vaut 4 pour
  Hugo, Maxime, Sam, Milou, Owen et Hélène, sinon 0.
- Passer `view.speech_face`. La réplique et le visage sont tirés séparément, sans répétition immédiate.
- `view.speech_rate` vaut 0,42, 0,48, 0,54 ou 0,46. Le synthétiseur vocal du client doit l'utiliser.
  Incrémenter `speech_serial` signale une nouvelle réplique. Mac : `fr-CA` puis `fr-FR`. Windows : voix française SAPI seulement.
- Poses : `BF_POSE_INTRO`, `BF_POSE_TALK`, `BF_POSE_FLY` (Sam).

Tirage à l'effacement de lignes (une voix au hasard dans le bassin, puis Owen si le niveau monte,
ce qui remplace la bulle) :

| Lignes | Bassins |
| --- | --- |
| 1 | Hugo, Sam, Hélène |
| 2 | Maxime, Sam, Hélène |
| 3 | Sam, Hélène |
| 4 | Milou, Sam, Hélène |
| montée de niveau | Owen, après le locuteur de l'effacement |
| partie perdue | Hélène |

Textes : `bf_character_name`, `bf_character_role`, `bf_speech_line(who, kind, index)`,
`bf_intro_lines`, `bf_quip_count`. Ne pas réécrire les répliques dans le client.

## Musique

Tout est procédural dans `music.c` et `synth.c`. Aucun échantillon.

`bf_music_style_count()` vaut 15. `bf_music_style_name` et `bf_music_base_bpm` :

| Index | Nom | Tempo de base |
| --- | --- | --- |
| 0 | Puce | 138 |
| 1 | Guitare | 126 |
| 2 | Hip-hop | 92 |
| 3 | Country | 112 |
| 4 | Bluegrass | 168 |
| 5 | Disco | 120 |
| 6 | Funk | 108 |
| 7 | Punk | 176 |
| 8 | Classique | 84 |
| 9 | Hillbilly | 118 |
| 10 | Rockabilly | 148 |
| 11 | Disco-funk | 122 |
| 12 | Grunge | 96 |
| 13 | Folklore | 88 |
| 14 | Aleatoire | résolu en 0..13 au début de la partie |

Mélodie commune : transcription originale de Korobeiniki en la mineur (`kMelody`, 48 notes MIDI).
Le rythme, la basse et les timbres changent avec le style. La dent de scie passe par une saturation
(`tanh`) dans le synthé, ce qui sert de guitare et de grunge sans échantillon.

| Style | Groove |
| --- | --- |
| Puce | Carrés, basse triangle, caisse et caisse claire sur les temps |
| Guitare | Lead et quinte en dent de scie saturée, basse en noires |
| Hip-hop | Lead rare, basse syncopée à l'octave, grosse caisse boom-bap (temps 1 et levé de 3), caisse claire sur 2 et 4 |
| Country | Lead triangle, basse sur 1 et 3, caisse claire sur 2 et 4 |
| Bluegrass | Banjo (carrés courts, une double-croche sur deux), basse boom-chick |
| Disco | Four-on-the-floor, basse sinus à l'octave, charleston sur les croches |
| Funk | Accords courts, basse syncopée, grosse caisse décalée |
| Punk | Lead carré fort en croches, grosse caisse sur chaque temps |
| Classique | Cordes sinus, basse à l'octave, tierce, aucune batterie |
| Hillbilly | Fiddle en croches (scie), basse deux temps |
| Rockabilly | Lead en noires, slap sur 2 et 4 |
| Disco-funk | Four-on-the-floor, basse octave poussée en syncope, stab de quinte |
| Grunge | Lead saturé à l'octave grave, couche de bruit, grosse caisse sourde |
| Folklore | Bourdon sinus, lead triangle, quinte, aucune batterie |

Tempo réel, dans le synthé, mêmes règles pour tous les styles :

- `bpm = base * min(1,40, 1 + 0,02 * niveau)`
- si une colonne atteint la rangée 15 ou plus (`bf_stack_high`) : `bpm *= 1,32`,
  et retour à la normale dès que la pile redescend
- hors partie : `base * 0,85`
- volume `volume/10` ; pendant une réplique (`speech_ms > 0`) le mixage musical est ramené à 28 %
- musique coupée : l'horloge avance, la sortie est silencieuse
- pause : silence, horloge figée

`bf_music_tones(level, style, step, calm, out, cap)` : le second argument est l'**index de style**
0..13, et non plus un numéro de mode. Les clients n'ont pas à l'appeler : `bf_audio_render` le fait.

## Évènements et rendu 3D

`bf_poll_event` puis `bf_event_type` / `bf_event_a` / `bf_event_b` / `bf_event_c` /
`bf_event_cell_count` / `bf_event_cell`.

`BF_EVT_CLEAR` porte les cases effacées (pour le vol vers la caméra).
`BF_EVT_LOCK`, `BF_EVT_LEVEL`, `BF_EVT_GAMEOVER` restent émis.
`BF_EVT_HARDDROP`, `BF_EVT_HOLD`, `BF_EVT_MORPH`, `BF_EVT_POWER`, `BF_EVT_CASCADE` ne sont plus produits.

Maillage : `bf_mesh_rounded_cube` (CCW, normales vers l'extérieur, demi-taille 0,5).
Matrices colonne-majeur, NDC z dans [0, 1] (Metal et D3D).
`bf_camera_look`, `bf_fly_*`, `bf_particle_burst`, `bf_particle_integrate`.
La refonte visuelle (MSAA, bloom, panneaux) n'est pas dans le cœur.

## Déjà branché dans les clients

Minimum seulement, pour compiler et respecter les règles :

- X = `ROT_CW`, Z = `ROT_CCW`. Flèche haut, espace et C ne sont pas mappés.
- Un seul aperçu (`next0`). Plus de dessin de la réserve.
- `bf_character_parts` reçoit `speech_face`.
- Le débit vocal utilise `speech_rate`.

Il reste au client d'interface : dessiner le sélecteur de style, les boutons souris,
sauver les options, appliquer `fullscreen`, et remplacer l'ancien écran (modes, réserve, bannières).

## Chantier créatif (commentateur, succès, joual)

Modules autonomes, sans effet sur les règles ni la physique :

- `bf_slogan` / `bf_ambiance` : phrases d'accueil et d'ambiance.
- `bf_over_titre` / `bf_over_sous_titre` : fin de partie selon score, niveau, lignes, record.
- `BfCommentateur` : réagit à `BF_EVT_CLEAR`, `LEVEL`, `GAMEOVER`, pile haute, record. Anti-spam et rotation.
- `BfSucces` : 24 trophées, fichier texte local (`bf_succes_load` / `bf_succes_save`). Voir `succes.md`.
- `bf_partie_commence` : le record de départ et la session de succès se prennent au vrai début d'une partie, pas au retour de pause.
- `BfJoualSecret` : taper `FUGERE` ou `JOUAL` bascule le mode « Joual en feu » (répliques plus déjantées).

Le client nourrit les évènements déjà lus par `bf_poll_event`. Le cœur de jeu n'appelle pas ces modules.
