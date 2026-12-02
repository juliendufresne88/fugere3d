#!/bin/zsh
# Rendu hors écran de la vraie scène de l'île (sources de la copie de travail en lecture seule), avec / sans feuilles.
cd ~/TetrisGilligan || exit 1
LOG="$HOME/TetrisGilligan/contrib/feuilles/logs/scene-$(date +%H%M%S).log"
exec > >(tee "$LOG") 2>&1
S=macos/Sources/BlocFugeur3D
echo "== Compilation du banc « scène réelle » (build dans contrib/feuilles/build/scene)"
swiftc -swift-version 5 -O -module-name FeuScene -I contrib/feuilles/build/cmodule $S/Globe/*.swift $S/Eclairage/*.swift $S/Particules/*.swift \
  $S/PersonnagesV3/*.swift $S/CameraGags3D/*.swift $S/CameraGags/*.swift $S/Audio/*.swift $S/Feuilles/*.swift \
  contrib/feuilles/integration/scene/main.swift -o contrib/feuilles/build/scene/feu-scene 2>&1 | grep -E "error|warning: unre" ; echo "build rc=${pipestatus[1]}"
echo "== Rendu (histoire 8 → 23 s, captures à 21,0 / 21,6 / 22,5 s)"
./contrib/feuilles/build/scene/feu-scene "$PWD" "$PWD/captures-gilligan/feuilles-integrees" 2>&1 | grep -v "^\[jeu\] perf"
echo "SCENE_CMD_DONE"
