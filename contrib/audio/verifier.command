#!/bin/zsh
# Vérification du module audio Tetris Gilligan. N'écrit QUE dans ce dossier (build/ + verifier.log).
setopt NULL_GLOB EXTENDED_GLOB
HERE="${0:A:h}"
cd "$HERE" || exit 1
ROOT="${HERE:h:h}"          # ~/TetrisGilligan (lecture seule)
mkdir -p build build/cmodule
LOG="$HERE/verifier.log"
: > "$LOG"
say() { print -r -- "$*" | tee -a "$LOG"; }
run() {
  local label="$1"; shift
  say ""
  say "== $label"
  say "\$ $*"
  "$@" 2>&1 | tee -a "$LOG"
  local rc=${pipestatus[1]}
  say "-> code de sortie : $rc"
  return $rc
}
say "Vérification audio Tetris Gilligan — $(date '+%Y-%m-%d %H:%M:%S %Z')"
say "Dossier : $HERE"
swiftc --version 2>&1 | tee -a "$LOG"
SRC=(Sources/*.swift)
APP=("$ROOT"/macos/Sources/BlocFugeur3D/**/*.swift)
say "Fichiers du module : ${#SRC} ; sources de l'app (lecture seule, récursif) : ${#APP}"

run "1. Typecheck du module seul (Swift 6, mode strict)" swiftc -swift-version 6 -typecheck "${SRC[@]}"; R1=$?

cat > build/cmodule/module.modulemap <<MM
module CBlocFugeur {
  umbrella "$ROOT/core/include"
  export *
}
MM
run "2. Typecheck module + sources actuelles de l'app (dont CameraGags/GagAudio et Globe) — collisions de noms" \
  swiftc -swift-version 6 -parse-as-library -typecheck -module-name BlocFugeur3D -I build/cmodule "${APP[@]}" "${SRC[@]}"; R2=$?

run "3. Compilation de l'exécutable de test (-O)" swiftc -swift-version 6 -O -module-name TgAudioTests "${SRC[@]}" Tests/main.swift -o build/tg-audio-tests; R3=$?

R4=99
if [[ $R3 -eq 0 ]]; then
  run "4. Tests headless (rendu en mémoire + WAV de prévisualisation)" ./build/tg-audio-tests build; R4=$?
fi
say ""
say "BILAN : typecheck module=$R1 · typecheck avec app=$R2 · build tests=$R3 · tests=$R4"
say "VERIFIER_DONE"
