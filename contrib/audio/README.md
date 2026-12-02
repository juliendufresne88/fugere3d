# Tetris Gilligan · module audio (effets sonores et ambiances de la nouvelle séquence)

Module Swift autonome dans `~/TetrisGilligan/contrib/audio/`. **Tous les sons sont synthétisés en code** :
aucun fichier audio externe, aucun échantillon, aucun son sous droits. La boucle tropicale est une
composition originale (mélodie et accompagnement écrits pour ce module).
Le module ne modifie aucun autre fichier du projet.

Écrit par Madame Proprette Kosinski pour Master-Bait · LaVerge, le 26 novembre 2026.

## Événements (`TgSfxEvent`)

| Cas | Type | Durée | RMS visé | Contenu |
|---|---|---|---|---|
| `earthquakeRumble` | boucle | 8 s | -17 dBFS | Bruit brun très grave et sous-graves de 31 et 37,5 Hz, avec des poussées lentes. Une saturation douce ajoute des harmoniques, pour que le grondement s'entende aussi sur les haut-parleurs d'un portable. Cliquetis de débris intermittents et 5 chocs sourds. |
| `tectonicCrack` | ponctuel | 2,8 s | -19 | Gémissement de roche (bande résonante qui descend, de 140 à 80 Hz), frottement granuleux, 8 craquements secs, puis un grand craquement final avec son grondement. |
| `islandSinking` | ponctuel | 6 s | -20 | Grondement qui descend (de 70 à 35 Hz), boue qui clapote, eau qui monte, 46 bulles de plus en plus nombreuses, et un « gloup » d'aspiration à 5 s. |
| `volcanoRumble` | boucle | 10 s | -18 | Grondement profond, lave qui bouillonne, 26 éclats de lave. |
| `volcanoEruption` | ponctuel | 5,5 s | -16 | Explosion (30 Hz qui descend, souffle), rugissement du jet avec un balayage de 250 à 600 Hz, 60 débris et 6 chutes de roches. |
| `waterfall` | boucle | 8 s | -20 | Rideau d'eau (bruit filtré entre 250 Hz et 5 kHz), grondement du bassin, 160 gouttelettes. |
| `oceanWaves` | boucle | 12 s | -21 | 3 vagues par boucle (montée de 1,4 s, déferlement, retrait), écume aiguë et ressac de fond. |
| `atmosphereWind` | boucle | 10 s | -22 | Sifflement résonant qui ondule, base sourde et rafales. |
| `samRaftStretch` | ponctuel | 1,7 s | -18 | Étirement en caoutchouc (scie adoucie et formant qui monte, couinements), puis un **boing** de ressort à vibrato amorti. |
| `landing` | ponctuel | 1,8 s | -20 | Éclaboussure et gouttes, choc du radeau sur le sable, « pouf » de sable, craquement de bois, 4 pas dans le sable. |
| `samToToucan` | ponctuel | 2,6 s | -20 | Arpège de cloches (pentatonique montante), whoosh, pop, deux cris de toucan cartoon (nasal et râpeux), paillettes. |
| `cameraButtKick` | ponctuel | 1,2 s | -18 | Claque (transitoire, claquement, coup grave), « boïnk » montant, puis un sifflet à coulisse qui s'envole. Reste cartoon, rien de vulgaire. |
| `tropicalLoop` | boucle | 16 s | -18 | Musique originale à 120 BPM, 8 mesures, en fa majeur (fa, rém, sib, do, fa, lam, sib-do, fa). Steel drum à la mélodie, marimba à contretemps, basse pincée, bongos, shaker. |

`TgSfxEvent.spec` donne `isLoop`, `duration`, `targetRMSdB`, `defaultGain` (équilibre de mixage) et `label`.

## Fichiers

| Fichier | Rôle |
|---|---|
| `Sources/TgSfxEvent.swift` | L'enum des événements et leurs caractéristiques attendues, partagées par le rendu et les tests. |
| `Sources/TgSfxDSP.swift` | Briques de synthèse : générateur aléatoire déterministe, filtres à un pôle et biquads, enveloppes, limiteur doux, mastering (RMS visé, crête ≤ 0,95), fondus. Contient aussi `tgSfxCircular` et `tgSfxAddCircular`, qui assurent des boucles sans clic. |
| `Sources/TgSfxSynth.swift` | `TgSfxSynth.render(_:)` : rendu de chaque son. Fonctions pures, non isolées : on peut les appeler hors du fil principal. |
| `Sources/TgTropicalLoop.swift` | La boucle musicale originale : partition et instruments. |
| `Sources/TgSfxPlayer.swift` | `TgSfxPlayer`, un lecteur AVAudioEngine **séparé** de `GagAudioPlayer`. Contient aussi `TgSfxAction`, `TgSfxCue`, `TgSfxTimeline` et la timeline `TgSfxTimeline.exampleSequence` (minutage donné à titre d'exemple). |
| `Tests/main.swift` | Tests headless (94 vérifications), WAV de prévisualisation et mixage hors ligne de l'exemple. |
| `verifier.command` | Script zsh ouvert dans Terminal.app. Il fait les deux typechecks, construit les tests et les lance, avec une sortie `tee` dans `verifier.log`. Il n'écrit que dans ce dossier. |
| `build/` | Sorties régénérables : `tg-audio-tests`, `preview/*.wav`, `cmodule/module.modulemap` (en lecture seule vers `core/include`). |

### Écouter

Les fichiers sont dans `build/preview/`, en mono 16 bits à 44,1 kHz :
- un fichier `.wav` par son ponctuel ;
- un fichier `-x2.wav` par boucle (deux tours, pour entendre la jointure) ;
- `tropicalLoop-x3.wav` (trois tours) ;
- `sequence-exemple-30s.wav`, le mixage de `exampleSequence` simulé hors ligne.

## API

```swift
let sfx = TgSfxPlayer(masterVolume: 0.8)      // nil si l'audio ne démarre pas : on continue en silence
sfx?.preload()                                // ≈ 135 ms en -O pour les 13 sons (mesuré pendant les tests)

sfx?.trigger(.tectonicCrack)                  // ponctuel (volume 0…1 optionnel)
sfx?.start(.earthquakeRumble, volume: 1, fadeIn: 1.0)   // ambiance en boucle
sfx?.setVolume(.earthquakeRumble, 0.4, ramp: 2)         // volume par événement, éventuellement en rampe
sfx?.stop(.earthquakeRumble, fadeOut: 2.0)
sfx?.stopAll(fadeOut: 1.0)
sfx?.masterVolume = 0.6
sfx?.isPlaying(.oceanWaves)
sfx?.update(dt: dt)                           // À CHAQUE IMAGE : fait avancer fondus et rampes
sfx?.shutdown()

// Minutage par cues (pur, testable) :
var tl = TgSfxTimeline([TgSfxCue(time: 0, action: .start(.oceanWaves, volume: 1, fadeIn: 2)), ...])
for a in tl.advance(to: sequenceTime) { sfx?.perform(a) }
```

- `trigger` sur un événement en boucle équivaut à `start`. `start` sur une boucle qui joue déjà ne la
  redémarre pas, il remonte seulement son fondu.
- `stop` ou `setVolume` avec un fondu supérieur à 0 **exigent** des appels à `update(dt:)`. Avec 0, l'effet est immédiat.
- Volume final d'une voix = volume de l'événement × fondu × `spec.defaultGain` × `masterVolume`.
- Pour ne pas figer l'image : on peut calculer les sons hors du fil principal avec
  `Task.detached { TgSfxSynth.render(e) }`, puis les installer sur le fil principal avec `sfx.install(e, samples:)`.

### Cohabitation avec GagAudio (camera-gags)

Les préfixes sont distincts (`TgSfx*`, `TgTropicalLoop`, `tgSfx*`) : aucun nom n'est partagé avec `GagAudio`,
`GagSynth`, `GagAudioPlayer`, `GilliganSounds` ou `tgLog`. Le typecheck avec les 28 sources de l'app l'a
confirmé. Chaque lecteur a son propre `AVAudioEngine`, qui se mixe dans la sortie système.
`GagAudioPlayer.handle(.stopAll)` ne coupe donc **pas** `TgSfxPlayer` : il faut appeler les deux
`shutdown()` (voir le point 5 ci-dessous).

## Points d'accroche dans le code existant (rien n'a été modifié)

État lu le 26 novembre 2026 vers 9 h 30, heure de Toronto. La nouvelle séquence (tremblement de terre,
volcan, radeau, etc.) **n'est pas encore codée** : aucune occurrence dans `macos/Sources` ni dans
`PLAN-GILLIGAN.md`. Les ancrages ci-dessous suivent le schéma déjà utilisé pour camera-gags dans
`macos/Sources/BlocFugeur3D/GilliganMode.swift`. Les numéros de ligne sont indicatifs.

1. **Copie du module** : comme pour camera-gags (`macos/Sources/BlocFugeur3D/CameraGags/`), copier
   `contrib/audio/Sources/*.swift` dans un sous-dossier de la cible, par exemple
   `macos/Sources/BlocFugeur3D/Audio/`. SwiftPM le compile sans changer `Package.swift`
   (AVFoundation y est déjà lié).
2. **Propriété** : dans `GilliganView`, à côté de `var gagAudio: GagAudioPlayer?` (l. 168), ajouter
   `var sfx: TgSfxPlayer?` et, si on utilise des cues, `var sfxTimeline: TgSfxTimeline?`.
3. **Création et préchargement** : dans `begin(volume:)` (l. 199), faire
   `sfx = TgSfxPlayer(masterVolume: max(0.4, volume)); sfx?.preload()`.
   On peut aussi le faire au début de la nouvelle séquence, ou hors du fil principal comme expliqué plus haut.
4. **Tick** : dans `step()` (l. 414), à côté de `if let i = intro, i.active { i.tick(Float(dt)) }` (l. 443),
   ajouter `sfx?.update(dt: Float(dt))`. Si on utilise une timeline, ajouter aussi
   `if var tl = sfxTimeline { for a in tl.advance(to: tSeq) { sfx?.perform(a) }; sfxTimeline = tl }`,
   où `tSeq` est le temps écoulé depuis le début de la nouvelle séquence.
5. **Arrêt** :
   - dans `shutdown()` (l. 209, où il y a déjà `gagAudio?.shutdown()`), ajouter `sfx?.shutdown(); sfx = nil` ;
   - dans `skipTransition()` (l. 308), ajouter `sfx?.stopAll(fadeOut: 0)` ;
   - la sortie par Échap (`host?.exitGilligan()`, l. 390, puis `GameView.exitGilligan()` dans `App.swift`
     l. 996) passe déjà par `shutdown()`.
6. **Déclenchements de la nouvelle séquence** : quand ses phases existeront, appeler `trigger`, `start` et
   `stop` dans son callback de phase, sur le modèle de `g.onPhaseChange` (globe, l. 227) ou de
   `i.onPhaseChange` (gags, l. 282). On peut aussi recaler `TgSfxTimeline.exampleSequence` sur ses vrais
   temps : son ordre suit la description de Julien, mais ses temps sont arbitraires.
7. **Minutage global** : si la séquence s'insère dans la transition, il faudra mettre à jour
   `totalTransition` (l. 153).
8. **Musique du jeu** : la boucle tropicale peut servir d'ambiance pendant la partie (`startPlay`, l. 322)
   ou seulement pendant la séquence. C'est une décision d'intégration.

## Vérification

Lancer `open -a Terminal verifier.command`, puis lire `verifier.log`. Dernier résultat (26 novembre 2026,
9 h 35, heure de Toronto, Swift 6.3.2) :

```
1. typecheck du module seul (-swift-version 6)                        : code 0, aucun avertissement dans le module
2. typecheck du module + 28 sources actuelles de l'app (CameraGags, Globe) : code 0 (avertissements seulement dans l'app)
3. build de build/tg-audio-tests (-O)                                 : code 0
4. tests headless                                                     : RÉSULTAT : 94 OK, 0 ÉCHEC
```

Pour chacun des 13 sons, les tests vérifient :
- la durée exacte en échantillons ;
- l'absence de NaN et d'infini ;
- l'absence de saturation (crête ≤ 0,95 et aucun échantillon ≥ 0,99 ; crêtes mesurées entre 0,357 et 0,890) ;
- le niveau RMS à ±3 dB de la cible (tous mesurés exactement à la cible) ;
- une composante continue inférieure à 0,005.

Pour les sons ponctuels, ils vérifient aussi que le début et la fin sont sans clic.

Pour les boucles, ils vérifient que la jointure fin → début est continue : le saut et la courbure restent
sous le 99,9ᵉ centile des écarts internes, et le rapport de RMS entre les 50 ms de fin et de début est
entre 0,33 et 3. Ils vérifient aussi :
- le déterminisme ;
- le tempo exact de la boucle tropicale : 32 temps de 22 050 échantillons ;
- la timeline de cues : chaque cue jouée une fois, dans l'ordre, sans rejeu après un reset, et toutes
  d'un coup après un gros saut de temps ;
- le mixage hors ligne de 30 s, sans saturation ;
- l'écriture des 15 fichiers WAV.

Un spectrogramme du mixage et de la boucle tropicale répétée deux fois ne montre aucun artefact à la jointure.

## Limites

- **Rien n'a été écouté.** Les sons sont vérifiés numériquement et par spectrogramme seulement : le
  caractère (réalisme, effet comique) reste à valider à l'oreille par Julien avec les WAV de `build/preview/`.
- `TgSfxPlayer` (AVAudioEngine) n'a été que **typechecké** : il n'est jamais instancié ni joué dans les
  tests, pour ne produire aucun son. Les fondus dépendent des appels à `update(dt:)`.
- Tout est en mono, sans spatialisation ni réverbération.
- La boucle tropicale est volontairement simple : 16 s qui se répètent.
- Les sous-graves (moins de 40 Hz) ne passent pas sur les haut-parleurs d'un portable. Les harmoniques
  ajoutées compensent en partie.
- Le minutage de `exampleSequence` est arbitraire, en attendant que la séquence soit codée.
