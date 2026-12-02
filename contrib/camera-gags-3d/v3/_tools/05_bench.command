#!/bin/bash
# 05 — build release + banc hors écran v3 : 16 gags × 12 s simulées × {1080p, Retina} × {sans, avec} profondeur. Journal : _logs/05_bench.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/05_bench.log") 2>&1
echo "=== $(date) : début 05_bench (pid $$) ==="
swift build "${SPM[@]}" -c release --product g3d-bench; echo "code build g3d-bench : $?"
"$V3/_tmp/spm-build/release/g3d-bench" "$V3" "${1:-12}" "${2:-1080p,retina}" "${3:-sans,avec}"; echo "code : $?"
echo "=== $(date) : FIN 05_bench ==="
