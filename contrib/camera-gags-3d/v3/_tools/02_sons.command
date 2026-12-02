#!/bin/bash
# 02 — génère les sons WAV (synthèse locale CC0) dans assets/sounds. Journal : _logs/02_sons.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/02_sons.log") 2>&1
echo "=== $(date) : début 02_sons (pid $$) ==="
"$V3/_tmp/spm-build/release/g3d-tools" sons "$V3"; echo "code : $?"
echo "=== $(date) : FIN 02_sons ==="
