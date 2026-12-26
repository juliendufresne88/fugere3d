# Assets audio-visuels

Ce dépôt Git est volontairement léger. Les lots lourds restent hors historique.

## Versionnés (doivent être présents sur un clone)

- `macos/voices/*.mp3` — 52 voix des personnages + `intro_narration.mp3`. Fichier manquant : repli `AVSpeech`.
- `macos/voices/manifest_voix_fugere3d.json` — inventaire des 52 clips.
- `assets/audio/sfx/` — WAV PCM 16 bits (commun + blocs) et `manifest_sfx.json`. Fichier manquant : synthèse du cœur.
- `macos/sounds/intro-guitar-note.wav` et les WAV Gilligan / camera-gags-3d.
- `macos/globe-assets/story/*.jpg` — 20 textures 1024×1024 (`00`–`09`, `_diff` et `_nor`).
- `macos/vfx-assets/cc0/` — détail PBR et flipbooks CC0.
- `macos/particules-assets/` — atlas Kenney CC0.

Vérification :

```bash
python3 macos/verifier-assets.py
```

## Hors Git (clone neuf : mode dégradé)

| Chemin | Pourquoi absent | Comment le fournir | Sans le fichier |
| --- | --- | --- | --- |
| `macos/music/` | `.gitignore` | copier le lot v3 (FLAC/M4A/MP3) | puce procédurale du cœur |
| `macos/music-v4/` | `.gitignore` | copier le lot v4, mêmes noms | menus sur v3, sinon puce |
| `macos/pong3d-embarque/Pong 3D.app` | `*.app/` ignoré | `./reembarquer-pong.sh` | secret 5 clics VOIX inactif |

`./build-complet.sh` diagnostique ces absences et continue. `./build-complet.sh --strict` interrompt le build.

Quand les trois lots sont présents, la copie dans le bundle reste identique (`cp -c -R macos/music macos/music-v4 …` et embarquement de Pong 3D).

## Cohérence

- Musique fichier → `FileMusic.swift` ; catalogue vide → synthé du cœur.
- Voix fichier → `App.swift` (`voices/<qui>_<intro|quip|over>_<n>.mp3`) ; sinon synthèse `fr-CA`.
- SFX WAV → `BfSfxPlayer` (Mac, `AVAudioPlayer`) et `sfx_win.c` (Windows, décodeur RIFF) sur `bf_poll_event` ; sinon `core/src/synth.c`.
- VFX → `VfxSlots.swift` ; dropin, puis CC0, puis procédural. La teinte reste celle de la palette.
