#!/bin/bash
# 00 — build release de g3d-tools puis sonde v3 (images dans _tmp/sonde/). Journal : _logs/00_sonde.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/00_sonde.log") 2>&1
echo "=== $(date) : début 00_sonde (pid $$) ==="
swift build "${SPM[@]}" -c release --product g3d-tools; echo "code build g3d-tools : $?"
"$V3/_tmp/spm-build/release/g3d-tools" sonde "$V3"; echo "code sonde : $?"
echo "=== $(date) : FIN 00_sonde ==="
