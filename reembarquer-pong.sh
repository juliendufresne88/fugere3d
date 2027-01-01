#!/bin/bash
# Réembarque la dernière app Pong 3D WIP (compilée, lecture seule sur ~/Pong3D) dans macos/pong3d-embarque/.
# L'ancienne copie est DÉPLACÉE (jamais supprimée) dans macos/pong3d-embarque/.precedents/.
# Usage : ./reembarquer-pong.sh [--dry-run]    puis ./build-complet.sh   (ou REEMBARQUER_PONG=1 ./build-complet.sh)
# Variables de test : PONG_WIP_SRC (app source), PONG_EMB_DIR (dossier cible).
set -euo pipefail
cd "$(dirname "$0")"
if [ ! -f core/Makefile ] || [ ! -d macos ]; then
    echo "mauvais dossier: $PWD (lancer depuis la racine du dépôt fugere3d)"
    exit 2
fi
SRC="${PONG_WIP_SRC:-$HOME/Pong3D/macos/wip/Pong 3D WIP.app}"
DIR="${PONG_EMB_DIR:-macos/pong3d-embarque}"
DST="$DIR/Pong 3D.app"
DRY=0; [ "${1:-}" = "--dry-run" ] && DRY=1
[ -x "$SRC/Contents/MacOS/Pong-3D" ] || { echo "app WIP introuvable : $SRC"; exit 1; }
if stat -f %Sm "$SRC/Contents/MacOS/Pong-3D" >/dev/null 2>&1; then
    echo "source : $SRC ($(stat -f %Sm "$SRC/Contents/MacOS/Pong-3D"), $(stat -f %z "$SRC/Contents/MacOS/Pong-3D") octets)"
else
    echo "source : $SRC ($(stat -c %y "$SRC/Contents/MacOS/Pong-3D"), $(stat -c %s "$SRC/Contents/MacOS/Pong-3D") octets)"
fi
if [ "$DRY" = 1 ]; then echo "(simulation : rien n'est modifié)"; exit 0; fi
mkdir -p "$DIR/.precedents"
if [ -e "$DST" ]; then mv "$DST" "$DIR/.precedents/Pong 3D-$(date +%Y%m%d-%H%M%S).app"; fi
cp -R "$SRC" "$DST"
P="$DST/Contents/Info.plist"
# Identifiant embarqué : ca.krackhead.pong3d.embedded (PlistBuddy sur Mac, python3 ailleurs).
if command -v /usr/libexec/PlistBuddy >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ca.krackhead.pong3d.embedded" -c "Set :CFBundleName Pong 3D" -c "Set :CFBundleDisplayName Pong 3D" "$P"
elif command -v python3 >/dev/null 2>&1; then
    python3 - "$P" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, "rb") as fh:
    data = plistlib.load(fh)
data["CFBundleIdentifier"] = "ca.krackhead.pong3d.embedded"
data["CFBundleName"] = "Pong 3D"
data["CFBundleDisplayName"] = "Pong 3D"
with open(path, "wb") as fh:
    plistlib.dump(data, fh)
PY
else
    echo "impossible de réécrire Info.plist : PlistBuddy et python3 absents" >&2
    exit 1
fi
if command -v codesign >/dev/null 2>&1; then
    codesign --force --sign - "$DST" 2>&1 | tail -1
fi
if stat -f %z "$DST/Contents/MacOS/Pong-3D" >/dev/null 2>&1; then
    SZ=$(stat -f %z "$DST/Contents/MacOS/Pong-3D")
else
    SZ=$(stat -c %s "$DST/Contents/MacOS/Pong-3D")
fi
echo "Pong 3D réembarqué : $DST ($SZ octets) — lancer ./build-complet.sh pour l'intégrer au bundle."
