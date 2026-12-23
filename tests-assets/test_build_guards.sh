#!/bin/bash
# Vérifie les garde-fous d'assets de build-complet.sh sans lancer le build Mac.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/build-complet.sh"
ok=0
fail=0
check() {
    if eval "$2"; then
        echo "  OK     $1"
        ok=$((ok + 1))
    else
        echo "  ÉCHEC  $1"
        fail=$((fail + 1))
    fi
}

echo "=== garde-fous build-complet.sh ==="
bash -n "$SCRIPT"
check "syntaxe bash" "true"
check "option --strict documentée" "grep -q -- '--strict' '$SCRIPT'"
check "copie complète inchangée si les deux lots sont là" "grep -q 'cp -c -R macos/music macos/music-v4' '$SCRIPT'"
check "diagnostic musique v3" "grep -q 'macos/music manque' '$SCRIPT'"
check "diagnostic musique v4" "grep -q 'macos/music-v4 manque' '$SCRIPT'"
check "diagnostic Pong 3D" "grep -q 'Pong 3D.app manque' '$SCRIPT'"
check "mode dégradé annoncé" "grep -q 'mode dégradé' '$SCRIPT'"
check "plus d'exit 1 sec sur Pong absent" "! grep -q 'Pong 3D embarqué absent : macos/pong3d-embarque/Pong 3D.app\"; exit 1' '$SCRIPT'"

# Rejoue uniquement les fonctions de diagnostic dans un arbre temporaire.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/macos/pong3d-embarque"
# Extraire les helpers sans exécuter le build.
awk '
    /^dir_has_audio\(\)/ {keep=1}
    /^build\(\)/ {keep=0}
    keep {print}
' "$SCRIPT" > "$TMP/helpers.sh"

run_diag() {
    local strict="$1"
    (
        cd "$TMP"
        STRICT="$strict"
        HAVE_MUSIC=0
        HAVE_MUSIC_V4=0
        HAVE_PONG=0
        # shellcheck disable=SC1091
        source ./helpers.sh
        diagnose_optional_assets
    )
}

set +e
out=$(run_diag 0 2>&1)
rc=$?
set -e
check "clone sans lots : diagnostic code 0" "[ $rc -eq 0 ]"
check "clone sans lots : mentionne macos/music" "printf '%s' \"\$out\" | grep -q 'macos/music'"
check "clone sans lots : mentionne reembarquer-pong" "printf '%s' \"\$out\" | grep -q 'reembarquer-pong.sh'"
check "clone sans lots : propose --strict" "printf '%s' \"\$out\" | grep -q -- '--strict'"

set +e
out_strict=$(run_diag 1 2>&1)
rc_strict=$?
set -e
check "--strict sans lots : code non nul" "[ $rc_strict -ne 0 ]"
check "--strict sans lots : message d'arrêt" "printf '%s' \"\$out_strict\" | grep -q 'build interrompu'"

mkdir -p "$TMP/macos/music/tune" "$TMP/macos/music-v4/tune" "$TMP/macos/pong3d-embarque/Pong 3D.app/Contents/MacOS"
echo fake > "$TMP/macos/music/tune/01-a.flac"
echo fake > "$TMP/macos/music-v4/tune/01-a.flac"
echo fake > "$TMP/macos/pong3d-embarque/Pong 3D.app/Contents/MacOS/Pong-3D"
set +e
out_full=$(run_diag 0 2>&1)
rc_full=$?
set -e
check "lots présents : diagnostic silencieux" "[ $rc_full -eq 0 ] && [ -z \"\$out_full\" ]"

echo "RÉSULTAT tests garde-fous : $ok OK, $fail ÉCHEC"
[ "$fail" -eq 0 ]
