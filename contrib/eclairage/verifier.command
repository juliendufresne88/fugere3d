#!/bin/zsh
# Vérification du module éclairage Tetris Gilligan. N'écrit QUE dans contrib/eclairage/ (build/, logs/, captures/, patches/).
# Lancé dans une fenêtre Terminal visible ; chaque commande est affichée avant d'être exécutée.
setopt NULL_GLOB EXTENDED_GLOB
HERE="${0:A:h}"
cd "$HERE" || exit 1
ROOT="${HERE:h:h}"                       # ~/TetrisGilligan (lecture seule)
APPS="$ROOT/macos/Sources/BlocFugeur3D"
ETAPE="${1:-tout}"                       # tout | tests | harness
mkdir -p build/cmodule build/core logs captures patches
LOG="$HERE/logs/verifier-$(date '+%Y%m%d-%H%M%S').log"
ln -sf "$LOG" "$HERE/logs/dernier.log"
say() { print -r -- "$*" | tee -a "$LOG"; }
run() {
  local label="$1"; shift
  say ""
  say "== $label"
  say "\$ ${(j: :)${(q-)@}}"
  "$@" 2>&1 | tee -a "$LOG"
  local rc=${pipestatus[1]}
  say "-> code de sortie : $rc"
  return $rc
}
say "Vérification éclairage Tetris Gilligan — $(date '+%Y-%m-%d %H:%M:%S %Z') — étape : $ETAPE"
say "Dossier : $HERE"
swiftc --version 2>&1 | tee -a "$LOG"
SRC=(Sources/*.swift)
INTEG=(Integration/*.swift)
APP=("$APPS"/**/*.swift)
APP_PATCHE=(${APP:#*/Globe/GlobeRenderer.swift})
APP_PATCHE=(${APP_PATCHE:#*/Globe/GlobeShaders.swift})
APP_PATCHE+=(apercu-integration/patche/GlobeRenderer.swift apercu-integration/patche/GlobeShaders.swift)
# sous-ensemble de l'app pour le banc d'essai (comme tests-story de build-gilligan.sh, + rendu Globe)
G=("$APPS"/Globe/*.swift)
G=(${G:#*/GlobeScene.swift}); G=(${G:#*/GlobeView.swift})
SUB=("$APPS"/Particules/*.swift "$APPS"/PersonnagesV2/*.swift "$APPS"/CameraGags/*.swift "$APPS"/Audio/*.swift)
G_PATCHE=(${G:#*/GlobeRenderer.swift}); G_PATCHE=(${G_PATCHE:#*/GlobeShaders.swift})
G_PATCHE+=(apercu-integration/patche/GlobeRenderer.swift apercu-integration/patche/GlobeShaders.swift)
FW=(-framework Metal -framework MetalKit -framework AppKit -framework QuartzCore -framework ImageIO -framework CoreGraphics -framework AVFoundation -framework AudioToolbox)
say "Module : ${#SRC} fichiers + ${#INTEG} pont ; app (lecture seule) : ${#APP} fichiers"
cat > build/cmodule/module.modulemap <<MM
module CBlocFugeur {
  umbrella "$ROOT/core/include"
  export *
}
MM
R0=- R1=- R2=- R3=- R4=- R5=- R6=- R7=- R8=-
run "0. Copies patchées + diffs depuis les sources ACTUELLES de l'app (lecture seule)" python3 outils/generer_patch.py; R0=$?
if [[ $ETAPE == tout || $ETAPE == tests ]]; then
  run "1. Typecheck du module seul (Swift 6, concurrence stricte)" swiftc -swift-version 6 -typecheck "${SRC[@]}"; R1=$?
  run "2. Typecheck module + pont + TOUTES les sources actuelles de l'app (collisions de noms)" \
    swiftc -swift-version 6 -parse-as-library -typecheck -module-name BlocFugeur3D -I build/cmodule "${APP[@]}" "${SRC[@]}" "${INTEG[@]}"; R2=$?
  run "3. Typecheck de l'app avec l'intégration appliquée (copies patchées de GlobeRenderer/GlobeShaders)" \
    swiftc -swift-version 6 -parse-as-library -typecheck -module-name BlocFugeur3D -I build/cmodule "${APP_PATCHE[@]}" "${SRC[@]}" "${INTEG[@]}"; R3=$?
  run "4. Compilation des tests headless (-O)" swiftc -swift-version 6 -O -module-name EclairageTests "${SRC[@]}" Tests/main.swift -o build/eclairage-tests "${FW[@]}"; R4=$?
  if [[ $R4 -eq 0 ]]; then
    run "5. Tests headless (calculs + GPU + scène d'essai)" ./build/eclairage-tests captures/scene-essai; R5=$?
  fi
fi
if [[ $ETAPE == tout || $ETAPE == harness ]]; then
  run "6a. Banc d'essai AVANT (sources de l'app telles quelles)" \
    swiftc -swift-version 6 -O -module-name EclAvant "${G[@]}" "${SUB[@]}" Harness/main.swift -o build/harness-avant "${FW[@]}"; R6=$?
  run "6b. Banc d'essai APRÈS (copies patchées + module)" \
    swiftc -swift-version 6 -O -module-name EclApres "${G_PATCHE[@]}" "${SUB[@]}" "${SRC[@]}" "${INTEG[@]}" Harness/main.swift -o build/harness-apres "${FW[@]}"; R7=$?
  if [[ $R6 -eq 0 && $R7 -eq 0 ]]; then
    export TG_ROOT="$ROOT" PARTICULES_ASSETS_DIR="$ROOT/macos/particules-assets" TG_PERSO_DIR="$ROOT/macos/personnages-v2-assets"
    run "7a. Rendu AVANT 1600×900 -> captures/avant" ./build/harness-avant captures/avant avant 1600 900
    run "7b. Rendu APRÈS 1600×900 -> captures/apres" ./build/harness-apres captures/apres apres 1600 900; R8=$?
    export ECL_SANS_PNG=1
    run "8a. Performance AVANT 3456×2234 (écran Retina 16 po, sans PNG)" ./build/harness-avant logs/perf-retina avant 3456 2234
    run "8b. Performance APRÈS 3456×2234 (écran Retina 16 po, sans PNG)" ./build/harness-apres logs/perf-retina apres 3456 2234
    unset ECL_SANS_PNG
  fi
fi
say ""
say "BILAN : patch=$R0 · typecheck module=$R1 · avec app=$R2 · app patchée=$R3 · build tests=$R4 · tests=$R5 · harness avant=$R6 · harness après=$R7 · rendu après=$R8"
say "VERIFIER_DONE"
say "(fenêtre laissée ouverte)"
