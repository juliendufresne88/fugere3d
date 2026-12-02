#!/bin/bash
# 03 — tests swift-testing v1+v2+v3 (exige la ligne « Test run with N tests … passed »). Journal : _logs/03_tests.log + _logs/tests-brut.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/03_tests.log") 2>&1
echo "=== $(date) : début 03_tests (pid $$) ==="
swift build "${SPM[@]}" --build-tests "${TESTFLAGS[@]}"; echo "code build-tests : $?"
swift test "${SPM[@]}" "${TESTFLAGS[@]}" 2>&1 | tee "$V3/_logs/tests-brut.log"
echo "code de sortie swift test : ${PIPESTATUS[0]}"
grep -E "Test run with [0-9]+ tests? .*passed" "$V3/_logs/tests-brut.log" && echo "LIGNE DE BILAN TROUVÉE" || echo "PAS DE LIGNE « passed »"
echo "=== $(date) : FIN 03_tests ==="
