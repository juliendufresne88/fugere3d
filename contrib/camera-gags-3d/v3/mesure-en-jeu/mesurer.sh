#!/bin/bash
# mesurer.sh : mesure en jeu des gags 3D (v3), à lancer APRÈS une partie, une fois l'intégration faite.
# Le script lit le journal du jeu EN LECTURE SEULE (par défaut /tmp/tg-gilligan.log). Il écrit phases.csv, gags.csv
# et MESURE.md dans mesure-en-jeu/resultats/<date>/, ou dans --sortie.
# Il ne lance, n'arrête et ne tue AUCUN processus, et n'utilise pas sudo. Comment activer le journal : voir README.md.
#
#   ./mesurer.sh                                   # dernier journal, toutes les passes
#   ./mesurer.sh --passe derniere --etiquette "v3, profondeur prêtée"
#   ./mesurer.sh --journal /chemin/copie.log --sortie /chemin/dossier
set -euo pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
JOURNAL=/tmp/tg-gilligan.log
SORTIE=""
RESTE=()
while [ $# -gt 0 ]; do
  case "$1" in
    --journal) JOURNAL="$2"; shift 2 ;;
    --sortie) SORTIE="$2"; shift 2 ;;
    -h|--help) sed -n 2,11p "$0"; exit 0 ;;
    *) RESTE+=("$1"); shift ;;
  esac
done
[ -n "$SORTIE" ] || SORTIE="$ICI/resultats/$(date +%Y%m%d-%H%M%S)"
if [ ! -r "$JOURNAL" ]; then
  echo "journal introuvable ou illisible : $JOURNAL" >&2
  echo "Le jeu l'écrit tout seul (tgLog → /tmp/tg-gilligan.log) dès qu'une partie traverse le globe : voir $ICI/README.md" >&2
  exit 2
fi
PY=/usr/bin/python3
[ -x "$PY" ] || PY="$(command -v python3)"
echo "mesurer.sh : journal $JOURNAL ($(wc -l < "$JOURNAL" | tr -d ' ') lignes, lecture seule) → $SORTIE"
"$PY" "$ICI/mesure.py" --journal "$JOURNAL" --sortie "$SORTIE" ${RESTE[@]+"${RESTE[@]}"}
echo "résultats : $SORTIE/MESURE.md, $SORTIE/gags.csv, $SORTIE/phases.csv"
