# Assets VFX — Bloc Fugère 3D

Les textures ne remplacent jamais la palette du jeu. Le shader lit la luma, la normale et la rugosité ; la teinte vient de l'instance.

## Priorité de chargement

1. `dropin/` — packs payants, dès que Julien dépose les fichiers (`waiting_on_julien`).
2. `cc0/` — ambientCG, Poly Haven, JangaFX, déjà versionnés.
3. Repli procédural dans `VfxSlots.swift` — gélatine, gouttes, particules, fumée, feu.

Un fichier présent mais illisible n'est plus ignoré en silence : le chargeur journalise `VFX:` sur stderr et passe au candidat suivant.

## Slots en attente

| Dossier | Remplace | Repli actuel |
| --- | --- | --- |
| `dropin/substance-jello` | gélatine et gouttes | Ice001 / snow_02 + procédural |
| `dropin/megascans` | flaque | brown_mud_02 + procédural |
| `dropin/productioncrate` | flipbooks feu / fumée | JangaFX CC0, sinon flipbook 8×2 procédural |

Déposer les PNG/JPG nommés dans `SLOT.json`. Aucun autre changement de code n'est requis.

## Intégrité

```bash
python3 macos/verifier-assets.py
python3 macos/verifier-assets.py --strict   # échoue aussi si musique ou Pong 3D manquent
```
