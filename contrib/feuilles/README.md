# Tetris Gilligan 3D — décor de feuilles tropicales (PROTOTYPE, non intégré)

Des feuilles de jungle (fragments de palmes de cocotier, monstera, bananier, petites feuilles vertes,
jaunes ou séchées) tombent des cocotiers de l'île, flottent dans le vent devant la caméra, battent,
culbutent en « feuille morte », se posent sur le sable puis disparaissent en fondu. **Rien n'est branché
dans l'app** : module autonome + banc d'essai hors écran.

## Contenu
- `Sources/FeuillesGilligan/` — le module (préfixe `Feu`/`feu` pour tout, aucune collision vérifiée) :
  - `FeuTypes.swift` : `FeuConfig` (réglages + interrupteur), `FeuCamera`, uniformes.
  - `FeuShaders.swift` : `feuMetalSource` (compute `feu_simuler`, `feu_feuilleVS`, `feu_feuilleFS` HDR linéaire, `feu_feuilleFS_srgb`).
  - `FeuFeuilles.swift` : classe `FeuFeuilles` (simulation GPU, dessin instancié, émetteurs depuis les cocotiers).
- `harness/main.swift` — banc d'essai : fond = capture figée de la plage, feuilles 3D par-dessus, tests, captures, mesure GPU.
- `verifier.command` — tout refaire dans un Terminal visible (typecheck, collisions avec l'app, build, banc). Journal : `logs/verifier.log`.
- `captures/` — `feuilles-plage.png` (meilleure), `comparaison_avant-gauche_apres-droite.png`, `zoom-x2-centre.png`,
  `planche-contact.png`, `sequence/` (8 images à 0,2 s), `variantes/` (vent fort 2000 feuilles, calme 350), `perf-gpu.txt`.

## Comment ça marche
- **Simulation 100 % GPU** (une dispatch compute par image, 2 sous-pas) : gravité, traînée anisotrope (forte face au flux,
  faible sur la tranche → la feuille plane et glisse), couple d'alignement avec dépassement (balancement « feuille morte »),
  culbute autour de l'axe long, vent = moyenne + rafales lentes + turbulence. Vitesse et rotation bornées.
- **Apparition** : 75 % aux couronnes des cocotiers (émetteurs), 25 % « ambiantes » en amont du vent devant la caméra (10–42 m).
- **Fin de vie** : durée 9–16 s, ou posée au sol 2,5 s ; fondu tramé (pas de tri, profondeur écrite).
- **Rendu** : une grille 4×8 (64 triangles) par feuille, courbée (enroulement + creux) et ondulant selon la vitesse ;
  forme découpée dans le fragment shader ; éclairage deux faces : soleil, lumière à travers la feuille, ciel, reflet
  brillant sur le monstera, brouillard.

## Coût GPU (M5 Max, simulation + dessin, cible rgba16Float comme GlobeRenderer)
Voir `captures/perf-gpu.txt`. 500 feuilles (défaut) : ≈ 0,05 ms à 1600×900, ≈ 0,06 ms en Retina 3456×2234.
5000 feuilles : ≈ 0,2–0,4 ms. Budget 60 i/s : 16,67 ms.

## Interrupteur
- Code : `FeuConfig.enabled = false` (ou `feuilles.config.enabled = false` à chaud) — rien n'est encodé.
- Sans recompiler : lancer l'app avec `TG_FEUILLES=0`.
- Réglages : `count`, `wind`, `gust`, `scale`, `ambientShare`, `lifeMin/Max`, `fogDensity`, `opacity` (fondus de scène).

## Plan d'intégration (à faire plus tard, par celui qui tient la copie de travail)
1. Copier `Sources/FeuillesGilligan/*.swift` dans `macos/Sources/BlocFugeur3D/Feuilles/`. `Package.swift` ne change pas
   (même target), aucune ressource à copier dans `build-gilligan.sh`.
2. **Recommandé — dans la passe HDR de `GlobeRenderer`** (les feuilles passent alors derrière les cocotiers, le relief,
   les personnages) :
   - à l'init : `feu = try? FeuFeuilles(device: device)` ; `feu?.setEmitters(FeuFeuilles.emitters(palms: island.palmSpecs, model: islandModel))` ;
     `feuPipe = try feu?.drawPipeline(color: .rgba16Float, depth: .depth32Float)` ;
   - dans `encode(frame:)`, **avant** la passe principale : `feu.encodeSimulation(commandBuffer: cb, camera: FeuCamera(eye: f.eye, target: f.target, up: f.up, fovY: f.fovY, aspect: …), time: f.islandTime, dt: …)` ;
   - dans la passe principale, **après les opaques (terrain, cocotiers, maillages, personnages) et avant l'océan/la brume** :
     `feu.encodeDraw(into: e, pipeline: feuPipe)` ;
   - entrées par image : `feu.sunDir = f.sunDir`, `feu.flash = fx.flashIntensity` (éclairs), `feu.config.opacity` = 0 hors des phases de l'île
     (ex. visibles en `beach`, `hover`, `raftOrbit`, `samOrbit`; coupées pendant l'engloutissement si on veut) ;
     après l'enfoncement de l'île, refaire `setEmitters` avec le nouvel `islandModel` (ou couper les émetteurs : `setEmitters([])` → que des feuilles ambiantes).
   - Ombres : si l'éclairage de La Tannante est intégré, on peut ajouter le dessin des feuilles dans sa passe d'ombre (non fait ici).
3. **Accroche simple — dans `GlobeScene.encode`**, juste après `renderer.encode(...)` (≈ ligne 65) :
   `feu.encodeSimulation(...)` puis `feu.encodeOverlay(commandBuffer: commandBuffer, target: target, srgbOut: false)`.
   Plus facile, mais les feuilles sont toujours devant tout (pas d'occlusion) et après le tonemapping (couleurs à ajuster).
4. Le vent : `config.wind` en repère monde de l'île ; les feuilles ambiantes apparaissent du côté gauche de la caméra
   (biais codé pour un vent qui souffle vers la droite de l'écran) — à rendre dépendant du vent si la caméra tourne beaucoup.

## Limites du prototype
- Testé seulement hors écran sur une **image figée** du jeu, avec une caméra approximative : les feuilles sont dessinées
  **par-dessus** la capture (pas de vraie occlusion par les cocotiers, pas d'ombre des feuilles sur le sable).
- Les couronnes des cocotiers ont été repérées à la main sur la capture (12 points) ; dans le jeu on prend `palmSpecs`.
- Pas d'antialiasing des contours (découpe par `discard`) ; fondu tramé visible de près.
- Les feuilles posées ne prennent pas la pente du sol et ne flottent pas sur l'eau (elles s'arrêtent puis s'effacent).
- Rien n'a tourné dans l'app : coût mesuré dans le banc, pas dans la scène complète.
