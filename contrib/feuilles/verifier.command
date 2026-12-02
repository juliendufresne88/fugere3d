#!/bin/zsh
# Feuilles tropicales Tetris Gilligan 3D — vérifications + banc de rendu hors écran.
# N'écrit QUE dans ce dossier (build/, captures/, logs/). Ne compile pas l'app et ne la lance pas.
setopt NULL_GLOB EXTENDED_GLOB
HERE="${0:A:h}"
cd "$HERE" || exit 1
ROOT="${HERE:h:h}"          # ~/TetrisGilligan (lecture seule)
mkdir -p build/cmodule captures logs
LOG="$HERE/logs/verifier.log"
: > "$LOG"
say() { print -r -- "$*" | tee -a "$LOG"; }
run() {
  local label="$1"; shift
  say ""; say "== $label"; say "\$ $*"
  "$@" 2>&1 | tee -a "$LOG"
  local rc=${pipestatus[1]}
  say "-> code de sortie : $rc"
  return $rc
}
say "Feuilles Tetris Gilligan — $(date '+%Y-%m-%d %H:%M:%S %Z')"
say "Dossier : $HERE"
swiftc --version 2>&1 | tee -a "$LOG"
SRC=(Sources/FeuillesGilligan/*.swift)

run "1. Typecheck du module seul (Swift 6)" swiftc -swift-version 6 -parse-as-library -typecheck "${SRC[@]}"; R1=$?

cat > build/cmodule/module.modulemap <<MM
module CBlocFugeur {
  umbrella "$ROOT/core/include"
  export *
}
MM
APP=("$ROOT"/macos/Sources/BlocFugeur3D/**/*.swift)
APP=(${APP:#*/BlocFugeur3D/Feuilles/*})   # le module déjà intégré est remplacé par la version de ce dossier
say ""; say "Sources de l'app lues (lecture seule) : ${#APP}"
run "2. Typecheck avec les sources actuelles de l'app (collisions de noms)" \
  swiftc -swift-version 6 -parse-as-library -typecheck -module-name BlocFugeur3D -I build/cmodule "${APP[@]}" "${SRC[@]}"; R2=$?

run "3. Compilation du banc d'essai" swiftc -swift-version 5 -O -module-name FeuBanc "${SRC[@]}" harness/main.swift -o build/feu-banc; R3=$?

FOND="$HERE/harness/fond-plage.png"
R4=99
if [[ $R3 -eq 0 ]]; then
  run "4. Banc : simulation, tests, captures, variantes, coût GPU" ./build/feu-banc "$FOND" "$HERE/captures"; R4=$?
fi
if [[ $R4 -eq 0 ]]; then
  say ""; say "== 5. Captures produites"; ls -la captures captures/sequence captures/variantes 2>&1 | tee -a "$LOG"
fi
say ""
say "BILAN : typecheck module=$R1 · typecheck avec app=$R2 · build banc=$R3 · banc=$R4"
say "FEUILLES_DONE"
