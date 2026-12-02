#!/bin/bash
# 04 — build release de g3d-tools puis captures v3 avant/après + planches (_preview/). Journal : _logs/04_captures.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/04_captures.log") 2>&1
echo "=== $(date) : début 04_captures (pid $$) ==="
swift build "${SPM[@]}" -c release --product g3d-tools; echo "code build g3d-tools : $?"
"$V3/_tmp/spm-build/release/g3d-tools" captures-v3 "$V3"; echo "code captures-v3 : $?"
echo "=== $(date) : FIN 04_captures ==="
