# Banque croisée des régressions liées au renommage Tetris Gilligan → Tetris Gilligan

Journal partagé (Mac + store du bot). Ajouter une entrée par régression, sans écraser les précédentes.

---

## 2026-12-01 — Animation d'intro disparue au lancement de Tetris Gilligan (Mac)

- **Date / heure :** 1er décembre 2026, constaté vers 8 h 20 HE (America/Toronto, UTC-5), après la recompilation de 8 h 14 HE et le relancement via `/Applications/Tetris Gilligan.app` (PID 45759). L'intro était présente dans le build précédent de 7 h 58 HE (session lancée à 8 h 04 HE).
- **Symptôme :** Après le renommage et la recompilation, l'animation de début (cinématique Tetris Gilligan : trou noir, Jell-O, histoire du globe, puis écran titre) n'apparaissait plus. Le jeu ne s'ouvrait pas sous le mode Tetris Gilligan.
- **Cause exacte :** Pas une casse des fichiers d'intro, ni un mauvais nom de ressource après le renommage. Le lanceur `/Applications/Tetris Gilligan.app` (`BFLanceurMode=gilligan`) ouvrait le jeu avec `TG_AUTOTEST=key`, qui simule 6 appuis sur M (Musique) 3 s après l'ouverture pour entrer dans le mode caché. Dans les journaux `/tmp/tg-gilligan.log` du lancement de 8 h 20 HE :

  - 5 appuis M ont bien été envoyés ;
  - la série a été **cassée par « clic voice »** (clics sur le bouton VOIX) après le 5e appui ;
  - le 6e M a recommencé une nouvelle série, aussi cassée par un clic VOIX ;
  - le secret des **5 clics VOIX** a alors lancé **Pong 3D embarqué** au lieu de Tetris Gilligan.

  Le processus Pong 3D (PID 45522) est resté au premier plan. L'intro de Tetris Gilligan n'a donc jamais démarré (`DÉCLENCHEMENT Tetris Gilligan` absent pour cette session). Les sources d'intro (`IceIntro.swift`, `IntroReel.swift`, `GilliganIntroController`, `GilliganStory.swift`) et les assets étaient intacts. Le build de 7 h 58, lancé autrement (entrée manuelle par 6 clics Musique à 8 h 04), avait bien joué toute la cinématique jusqu'à `globe finished` puis `écran titre Gilligan`.
- **Fichiers touchés (correctif) :**
  - `macos/Sources/BlocFugeur3D/App.swift` — nouvelle variable d'environnement `TG_START=guiliam` (alias `gilligan`) : entrée directe par `enterGilligan()` après 0,6 s, sans simuler les touches ; `TG_AUTOTEST` conservé pour les tests.
  - `lanceurs-20261130/Lanceur.swift` — le mode `gilligan` passe `TG_START=guiliam` au lieu de `TG_AUTOTEST=key`.
  - `lanceurs-20261130/LISEZMOI.md` — documentation du nouveau lancement.
  - Relanceurs compilés et recopiés dans `/Applications/Tetris Gilligan.app` (et l'ancien `Tetris Gilligan.app`, même mode interne).
- **Correctif appliqué :** oui, sur Mac, suivi d'une recompilation via `build-complet.sh` et `faire-lanceurs.sh`, puis relance propre du jeu.
- **Vérification :** confirmée le 1er déc. 2026 à 8 h 31 HE. Lancement via `/Applications/Tetris Gilligan.app` (PID 49393, `TG_START=guiliam`). Journal `/tmp/tg-gilligan.log` : `lancement direct Tetris Gilligan (TG_START=guiliam)`, `DÉCLENCHEMENT Tetris Gilligan`, `étape: trou-noir`, puis bouclier Jell-O, pets, fondu en blocs, `globe stars` / `globe zoom`. Fenêtre : « Bloc Fugère 3D - Gilligan ». Aucun Pong 3D, aucune `transition sautée`.
- **Leçon à retenir (Windows et autres renommages) :** ne pas faire entrer dans un mode « secret » en simulant des appuis clavier/souris qui partagent l'écran avec d'autres secrets (ici 6× Musique vs 5× VOIX → Pong). Prévoir un drapeau d'entrée directe (`TG_START` / équivalent Windows) qui appelle la même fonction d'entrée que le code secret, afin que l'intro et la logique de jeu restent identiques. Avant un relancement de test, fermer aussi les instances accidentelles (Pong, ancien build). Un renommage de textes visibles ne doit pas s'appuyer sur des chemins d'autotest fragiles.

---

## 2026-12-01 — Adversaire / IA « devenu très mauvais » après le même lancement

- **Date / heure :** 1er décembre 2026, signalé juste après le lancement de 8 h 20 HE (America/Toronto, UTC-5).
- **Symptôme :** L'adversaire (IA / mode contre un adversaire) semblait très mauvais dans Tetris Gilligan, ou dans un mode associé (Bloc Fugère 3D / Pong 3D embarqué).
- **Comparaison build précédent (7 h 58 HE / backup `_backup-avant-25pts-20261201` en lecture seule) vs build actuel (8 h 14 HE) :**
  - **Tetris Gilligan / Bloc Fugère 3D :** aucun mode adversaire ou IA dans les sources Mac (`GilliganMode.swift`, `core/src/gilligan.c`, `core/src/game.c`). Le seul « fantôme » est la pièce guidée `tg_ghost_y` / `bf_ghost_cells` (aperçu de chute), pas un adversaire. Aucune heuristique, difficulté IA ou paramètre d'adversaire n'a été modifié par le renommage.
  - **Pong 3D embarqué :** c'est le seul mode du projet qui a une vraie IA (`/Users/juliendufresne/Pong3D/core/src/ai.c`, niveaux `PgAiLevel` : délai de réaction, vitesse max, erreur, prédiction). Le binaire embarqué provient de `macos/pong3d-embarque/Pong 3D.app` compilé le 1er déc. 2026 à 1 h 51 HE. Le rebuild de 8 h 14 n'a fait que recopier ce même binaire (mtime de copie 8 h 14, contenu inchangé depuis 1 h 51). L'IA de Pong est donc **identique** entre le build de 7 h 58 et celui de 8 h 14. Aucune retouche d'IA dans le renommage.
- **Cause exacte :** régression de lancement, pas une régression d'algorithme. Comme l'entrée Tetris Gilligan a échoué (voir l'entrée ci-dessus), le secret VOIX a ouvert **Pong 3D** (PID 45522) par-dessus le titre de Bloc Fugère 3D. L'« adversaire » alors visible était celui de Pong, lancé par accident, et non une IA de Tetris Gilligan devenue plus faible. Aucun changement de code IA à appliquer dans Pong ni dans Tetris.
- **Fichiers touchés :** aucun fichier d'IA modifié. Le correctif est le même que pour l'intro (entrée directe `TG_START=guiliam`, sans simulation d'appuis qui peut déclencher Pong).
- **Correctif appliqué :** oui, indirectement, via le correctif d'entrée du lanceur. Pas de patch dans `ai.c` ni dans le core Tetris.
- **Vérification :** confirmée le 1er déc. 2026 à 8 h 31 HE. Aucun processus Pong-3D après le lancement ; pas de `DÉCLENCHEMENT Pong 3D` dans le journal de cette session ; le joueur est dans Tetris Gilligan avec l'intro (voir l'entrée précédente).
- **Leçon à retenir (Windows et autres renommages) :** si un « adversaire devenu nul » est signalé juste après un renommage, vérifier d'abord qu'on est encore dans le bon jeu/mode (ici, un secret voisin avait ouvert Pong). Comparer les binaires et sources d'IA avec le build précédent avant de « réparer » une IA qui n'a pas bougé. Sur Windows, inventorier tous les codes secrets et entrées de mode pour qu'un lanceur dédié n'en déclenche pas un autre.


---

## 2026-12-01 — Décor qui obstrue la vue en mode caméra « derrière la raquette » (Pong 3D / Tetris Gilligan)

- **Date / heure :** 1er décembre 2026, signalé vers 8 h 28 HE (America/Toronto, UTC-5) pendant une partie sur le MacBook Pro, en mode caméra « Derrière votre raquette ».
- **Symptôme :** Dans plusieurs arènes, des éléments de décor bloquaient complètement la vision du joueur (raquette, balle, adversaire invisibles ou presque).
- **Cause exacte :** ce n'est pas une régression du renommage (les sources Pong 3D n'ont pas été touchées par le renommage Tetris Gilligan → Tetris Gilligan). C'est un conflit de placement 3D, déjà présent dans le décor régional :

  - Terrain : longueur Z = 20, largeur X = 12, hauteur Y = 6. Raquettes à z = ±9,4.
  - Caméra `PG_CAM_DERRIERE` : œil à (0, 5,7, ±16), cible (0, 1,8, ∓2), FOV vertical 56°. Côté par défaut « Près (devant) » = z positif ; « Loin (au fond) » = z négatif.
  - Le décor régional (`RegionScenery.swift`) est planté au fond de la salle (z ≈ -14 à -18), pensé pour la caméra trois-quarts (qui regarde depuis z = +16). Quand le joueur joue **Loin (au fond)**, l'œil se retrouve **dans** ou juste devant ces monuments, donc la vue est bouchée.
  - Les maquettes d'intérieur (`SectionArenes.swift`) respectent déjà des zones sûres (|x| ≥ 8 aux deux bouts, hauteurs limitées) et n'obstruent généralement pas le couloir central. En revanche, l'avatar du joueur (hauteur ≈ `body.height × 2,2`, souvent vers 4 m) se tenait à z = ±11,6 sur l'axe de la raquette, donc dans le cône de vue des deux côtés.

  **Arènes affectées (décor `RegionScenery` dans le couloir, surtout en vue « Loin ») :**

  | # | Arène | Éléments qui obstruaient |
  |---|---|---|
  | 0 | Manhattan, New York | gratte-ciel (stack x = -3, immeuble x = 2, tours voisines) à z = -17 |
  | 1 | Grand Canyon / Sonora, Arizona | mesa centrale (x = 1, largeur 8, hauteur 6,5) : blocage total ; cactus x = -1 |
  | 2 | Venice Beach / San Francisco | collines x = -4 et x = 5 ; pile du Golden Gate à x = 3 |
  | 3 | San Antonio, Texas | pumpjacks x = -3 et x = 2 ; moulin un peu à gauche |
  | 4 | Miami / Cap Canaveral, Floride | immeuble art déco x = -2 ; palmier x = 1 |
  | 5 | Chicago, Illinois | tour (stack x = -1) ; métro aérien « L » (largeur 40, z = -14) et wagons |
  | 6 | Boston / Cambridge, Massachusetts | clocher x = -4 ; bateau x = -1 ; érable x = 3 |
  | 7 | Rocheuses / Red Rocks, Colorado | montagnes (x = 4, largeur 16, hauteur 11 ; x = -9, largeur 14) : blocage total |
  | 8 | Chichén Itzá, Yucatán | pyramide El Castillo (x = 0, base 9, 9 terrasses) : blocage total ; papel picado à hauteur d'œil |
  | 9 | Guadalajara / Tequila, Jalisco | flèches de cathédrale à x = 0 et x = -4 (hauteur ≈ 9,4) : blocage total |
  | 10 | Ville de Mexico (CDMX) | stack / palais à x = 0 (largeur 3, hauteur ~15) : blocage total |
  | 11 | Monterrey, Nuevo León | Cerro de la Silla (jusqu'à x ≈ -2, hauteur 9) ; cheminées à x = 3, 5 et 7 |
  | 12 | Oaxaca | pyramide Monte Albán (x = -3, base 10) ; papel picado à y ≈ 5,2 ; cactus x = 1 |
  | 13 | Lac Baïkal / Sibérie | bouleau x = -3 (hauteur 6,5) ; isbas x = -6,5 et 5 ; Transsibérien à z = -17 |
  | 14 | Place Rouge, Moscou | bulbe central de Saint-Basile (x = 0) et mur rouge : blocage total |
  | 15 | Néva, Saint-Pétersbourg | façade de l'Ermitage (largeur 18, hauteur 4, toit au-dessus) : blocage total |
  | 16 | Kremlin de Kazan, Tatarstan | dôme de Qolşärif à x = 0 ; minarets à x = ±4 (hauteur 9) |
  | 17 | Iekaterinbourg / Oural | crêtes (largeurs 14–15) ; cheminées d'usine à x = -3, -0,8 et 1,4 |
  | 18 | Québec | Château Frontenac (largeur 12, hauteur 6, plus tourelles) : blocage total |
  | 19 | Colombie-Britannique | montagnes ; pont (largeur 8, piliers de 4 m) à x = -2 ; sapins x = -6 et 5 |
  | 20 | Ontario | immeuble à x = 0 (hauteur 8) ; tour CN à x = -4 ; érable x = 2 |
  | 21 | Alberta | montagne (largeur 18) et tour de Calgary à x = 0, z = -15,5, hauteur 11 : blocage total |
  | 22 | Manitoba | silos (jusqu'à x = -6,4) ; dôme / Golden Boy à x = 5 |
  | 23 | Nouvelle-Écosse | phare de Peggy's Cove à x = -3 (hauteur 9) sur un socle de largeur 8 |
  | 24 | Nouveau-Brunswick | rochers Hopewell (pilier à x = -3,6, hauteur 6) |
  | 25 | Prairies de la Saskatchewan | éolienne à x = 1 (hauteur 5) ; silo à x = -5,6 |
  | 26 | St. John's / Terre-Neuve | iceberg à x = 3 ; rangée de maisons « jellybean » ; drapeau à x = -6 |

  En vue **« Près »** (défaut), ces monuments restent un arrière-plan derrière l'adversaire et n'entrent pas dans le couloir. L'obstruction alors visible venait surtout de l'avatar du joueur, derrière la raquette.

- **Fichiers touchés (correctif, sources `/Users/juliendufresne/Pong3D` uniquement) :**
  - `macos/Sources/Pong3D/CameraCorridor.swift` — **nouveau** : garde générale du couloir caméra → ligne de fond (|x| ≤ 6,15, y ∈ [0,45, 10], z entre l'œil et un peu au-delà de la ligne de fond, plus 4 m derrière l'œil). Objets trop proches (distance AABB ≤ 1,6 m, typiquement un monument dans lequel on se trouve) : masqués. Objets un peu plus loin dans le couloir : alpha réduit jusqu'à 0,20 (silhouette d'ambiance). La table, les raquettes, la balle et le décor des coins (|x| ≥ 8) restent intacts. Autres caméras inchangées.
  - `macos/Sources/Pong3D/Renderer.swift` — application de la garde après l'assemblage des lots (arènes, décor régional, ville, phare, foule).
  - `macos/Sources/Pong3D/ExtraRender.swift` — en mode derrière, l'avatar du joueur (côté caméra) est décalé vers les gradins à x = -7,4 ; l'adversaire reste en place.
  - `macos/test/run-test-camera-corridor.sh` et `macos/test/test-camera-corridor-main.swift` — 11 assertions sur le masquage / le fondu / les cas intacts.
- **Correctif appliqué :** oui, sur Mac. Compilation `macos/build-wip.sh` réussie à 8 h 38 HE. Tests : `macos/test/run-test-camera-corridor.sh` (11/11 verts) et `core` `make test` (575 864 vérifications, 0 échec). Réembarquement via `reembarquer-pong.sh` dans `macos/pong3d-embarque/Pong 3D.app` (ancienne copie déplacée dans `.precedents/`), puis copie dans `macos/staging-complet/Bloc Fugère 3D.app/Contents/Resources/Pong3D/Pong 3D.app` (ancienne copie déplacée dans `staging-complet/.precedents/Pong 3D-avant-couloir-20261201-0839.app`). `build-complet.sh` n'a **pas** été relancé, pour éviter une collision avec le chantier intro/IA en parallèle. Zones protégées intactes (`_backup-avant-25pts-20261201`, `~/bf-combined`, `.precedents` seulement enrichis).
- **Vérification :** compilation et tests automatisés verts ; binaire embarqué (md5 `adc00a770e456e7679d6a28f961f2bce`, 1 427 216 octets, 8 h 39 HE) identique dans `pong3d-embarque` et dans l'app Bloc Fugère de `staging-complet`. Pour voir le correctif en jeu, relancer Pong 3D depuis Tetris Gilligan (le processus Bloc Fugère déjà ouvert charge encore l'ancien bundle tant qu'on n'a pas rouvert Pong).
- **Leçon à retenir (Windows et autres ports) :** un décor « derrière la table » calé pour une seule caméra (trois-quarts) devient un mur dès qu'on se place de l'autre côté. Prévoir une garde de couloir (masque / fondu selon la ligne de mire) plutôt que de vider les arènes, et ne jamais planter un monument à x ≈ 0, z ≈ ±16 si une caméra jouable s'y trouve. Reporter la même garde sur le port Windows z17 (`RegionScenery` / équivalent) pour la parité.
