#!/bin/bash
# 01 — compile le module v3, les outils (release) et vérifie la compilation des tests. Journal : _logs/01_build.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/01_build.log") 2>&1
echo "=== $(date) : début 01_build (pid $$) ==="
swift build "${SPM[@]}" -c release --product g3d-tools; echo "code g3d-tools : $?"
swift build "${SPM[@]}" -c release --product g3d-bench; echo "code g3d-bench : $?"
swift build "${SPM[@]}" --build-tests "${TESTFLAGS[@]}"; echo "code build-tests : $?"
echo "=== $(date) : FIN 01_build ==="
