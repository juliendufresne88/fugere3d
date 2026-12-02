#!/bin/bash
# tester.sh : tests de la mesure en jeu. Ne lance PAS le jeu et ne touche à aucun processus.
#  1) tests unittest de mesure.py sur des journaux d'EXEMPLE générés (fichiers dans v3/_tmp/mesure-tests/)
#  2) test de mesurer.sh de bout en bout sur un journal d'EXEMPLE
#  3) si un vrai journal existe (/tmp/tg-gilligan.log, ou $1), il est lu en lecture seule : empreinte md5, taille et date vérifiées avant/après
set -uo pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
V3="$(dirname "$ICI")"
REEL="${1:-/tmp/tg-gilligan.log}"
PY=/usr/bin/python3; [ -x "$PY" ] || PY="$(command -v python3)"
T="$V3/_tmp/mesure-tests/tester-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$T"
ECHECS=0
echo "== 1) unittest ($("$PY" --version 2>&1))"
if [ -r "$REEL" ]; then export MESURE_JOURNAL_REEL="$REEL"; fi
"$PY" "$ICI/test_mesure.py" -v || ECHECS=$((ECHECS+1))
echo "== 2) mesurer.sh sur un journal d'EXEMPLE"
"$PY" "$ICI/gen_exemple.py" "$T/journal-EXEMPLE.log"
if "$ICI/mesurer.sh" --journal "$T/journal-EXEMPLE.log" --sortie "$T/sortie-EXEMPLE" --etiquette "EXEMPLE synthétique (tester.sh)" \
   && head -1 "$T/sortie-EXEMPLE/MESURE.md" | grep -q "EXEMPLE" \
   && [ "$(wc -l < "$T/sortie-EXEMPLE/gags.csv" | tr -d ' ')" = 17 ]; then
  echo "OK mesurer.sh (EXEMPLE) : 16 gags + en-tête, MESURE.md étiqueté EXEMPLE"
else
  echo "ÉCHEC mesurer.sh (EXEMPLE)"; ECHECS=$((ECHECS+1))
fi
echo "== 3) vrai journal (lecture seule) : $REEL"
if [ -r "$REEL" ]; then
  A="$(md5 -q "$REEL" 2>/dev/null || md5sum "$REEL" | cut -d' ' -f1) $(stat -f '%z %m' "$REEL" 2>/dev/null || stat -c '%s %Y' "$REEL")"
  "$ICI/mesurer.sh" --journal "$REEL" --sortie "$T/sortie-vrai-journal" --etiquette "vrai journal existant, lu en lecture seule par tester.sh" || ECHECS=$((ECHECS+1))
  B="$(md5 -q "$REEL" 2>/dev/null || md5sum "$REEL" | cut -d' ' -f1) $(stat -f '%z %m' "$REEL" 2>/dev/null || stat -c '%s %Y' "$REEL")"
  if [ "$A" = "$B" ]; then echo "OK vrai journal inchangé ($A)"; else echo "ÉCHEC : le vrai journal a changé ($A → $B)"; ECHECS=$((ECHECS+1)); fi
else
  echo "(pas de vrai journal lisible : étape sautée)"
fi
echo "== tester.sh : $ECHECS échec(s) ; sorties dans $T"
exit $ECHECS
