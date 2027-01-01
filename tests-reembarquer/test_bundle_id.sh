#!/bin/bash
# Vérifie que reembarquer-pong.sh réécrit CFBundleIdentifier en ca.krackhead.pong3d.embedded.
# Construit une fausse Pong3D.app minimale, lance le script sur des dossiers temporaires,
# puis lit le plist (plutil si présent, sinon python3 plistlib).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/reembarquer-pong.sh"
ATTENDU="ca.krackhead.pong3d.embedded"
SOURCE_ID="ca.krackhead.pong3d"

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

lire_bundle_id() {
    local plist="$1"
    if command -v plutil >/dev/null 2>&1; then
        plutil -extract CFBundleIdentifier raw "$plist"
    else
        python3 - "$plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as fh:
    data = plistlib.load(fh)
print(data.get("CFBundleIdentifier", ""))
PY
    fi
}

echo "=== réembarquement Pong : identifiant embarqué ==="
bash -n "$SCRIPT"
bash -n "$0"
check "syntaxe bash des scripts touchés" "true"
check "le script écrit $ATTENDU" "grep -q 'CFBundleIdentifier $ATTENDU' '$SCRIPT'"
check "le script n'écrit plus com.crackheads.pong3d.embedded" "! grep -q 'Set :CFBundleIdentifier com.crackheads.pong3d.embedded' '$SCRIPT'"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

SRC="$TMP/Pong3D.app"
EMB="$TMP/embarque"
mkdir -p "$SRC/Contents/MacOS" "$EMB"
printf '#!/bin/sh\nexit 0\n' > "$SRC/Contents/MacOS/Pong-3D"
chmod +x "$SRC/Contents/MacOS/Pong-3D"
python3 - "$SRC/Contents/Info.plist" "$SOURCE_ID" <<'PY'
import plistlib, sys
path, bundle_id = sys.argv[1], sys.argv[2]
data = {
    "CFBundleIdentifier": bundle_id,
    "CFBundleName": "Pong 3D WIP",
    "CFBundleDisplayName": "Pong 3D WIP",
    "CFBundleExecutable": "Pong-3D",
    "CFBundlePackageType": "APPL",
}
with open(path, "wb") as fh:
    plistlib.dump(data, fh)
PY

check "fausse app source : identifiant $SOURCE_ID" "[ \"\$(lire_bundle_id '$SRC/Contents/Info.plist')\" = '$SOURCE_ID' ]"

(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$EMB" ./reembarquer-pong.sh
)

PLIST="$EMB/Pong 3D.app/Contents/Info.plist"
check "copie embarquée présente" "[ -f '$PLIST' ]"
OBTENU="$(lire_bundle_id "$PLIST")"
check "CFBundleIdentifier réécrit en $ATTENDU (obtenu : $OBTENU)" "[ '$OBTENU' = '$ATTENDU' ]"
check "l'identifiant source n'est plus celui de la copie" "[ '$OBTENU' != '$SOURCE_ID' ]"

echo
if [ "$fail" -eq 0 ]; then
    echo "OK $ok vérifications réembarquement Pong"
    exit 0
fi
echo "ÉCHECS : $fail (sur $((ok + fail)) vérifications)"
exit 1
