#!/bin/bash
# Archive et, si possible, image disque de « Bloc Fugère 3D.app ».
# Non destructif : une livraison déjà présente est déplacée dans dist/.precedents/.
# Usage : ./pack-mac.sh [chemin/vers/Bloc Fugère 3D.app]
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"
APP="${1:-macos/staging-complet/Bloc Fugère 3D.app}"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$ROOT/dist"
mkdir -p "$OUT/.precedents"

if [ ! -d "$APP" ]; then
    echo "application introuvable : $APP"
    echo "Construire d'abord avec ./build-complet.sh (macOS)."
    exit 1
fi
if [ ! -x "$APP/Contents/MacOS/Bloc-Fugere-3D" ]; then
    echo "exécutable manquant dans $APP"
    exit 1
fi

# Signature ad hoc : sceau du bundle, y compris Pong embarqué s'il est présent.
if command -v codesign >/dev/null 2>&1; then
    if [ -d "$APP/Contents/Resources/Pong3D/Pong 3D.app" ]; then
        codesign --force --sign - "$APP/Contents/Resources/Pong3D/Pong 3D.app"
    fi
    codesign --force --deep --sign - "$APP"
    codesign --verify --deep --strict "$APP"
    echo "codesign OK : $APP"
else
    echo "codesign absent : archive sans signature (hors macOS)."
fi

archive_aside() {
    local f="$1"
    if [ -e "$f" ]; then
        mv "$f" "$OUT/.precedents/$(basename "$f" | sed "s/\\.[^.]*$//")-$STAMP.$(echo "$f" | awk -F. '{print $NF}')"
    fi
}

ZIP="$OUT/Bloc-Fugere-3D-mac.zip"
archive_aside "$ZIP"
if command -v ditto >/dev/null 2>&1; then
    ditto -c -k --keepParent "$APP" "$ZIP"
else
    (cd "$(dirname "$APP")" && zip -qry "$ZIP" "$(basename "$APP")")
fi
echo "archive : $ZIP"

DMG="$OUT/Bloc-Fugere-3D-mac.dmg"
if command -v hdiutil >/dev/null 2>&1; then
    archive_aside "$DMG"
    STAGE=$(mktemp -d "${TMPDIR:-/tmp}/bf-dmg-XXXXXX")
    # Copie de travail : on ne déplace pas l'app de staging.
    ditto "$APP" "$STAGE/Bloc Fugère 3D.app"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "Bloc Fugère 3D" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
    # Copie de travail conservée hors du volume, jamais effacée.
    mv "$STAGE" "$OUT/.precedents/dmg-stage-$STAMP"
    echo "image disque : $DMG"
else
    echo "hdiutil absent : pas de DMG (zip seulement)."
fi
