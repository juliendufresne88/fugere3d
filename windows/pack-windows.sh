#!/bin/bash
# Compile blocfugeur.dll + BlocFugeur3D.exe, assemble un dossier portable
# et produit dist/Bloc-Fugeur-3D-win64.zip.
# Non destructif : toute livraison déjà présente est déplacée dans dist/.precedents/.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$ROOT/dist"
STAGE_NAME="Bloc-Fugeur-3D-win64"
STAGE="$OUT/$STAGE_NAME"
ZIP="$OUT/$STAGE_NAME.zip"
MINGW_CC="${MINGW_CC:-x86_64-w64-mingw32-gcc}"

if [ ! -f core/Makefile ] || [ ! -d windows ]; then
    echo "mauvais dossier: $PWD (lancer depuis la racine du dépôt fugere3d)"
    exit 2
fi
if ! command -v "$MINGW_CC" >/dev/null 2>&1; then
    echo "compilateur MinGW introuvable : $MINGW_CC"
    exit 1
fi
if ! command -v cmake >/dev/null 2>&1; then
    echo "cmake introuvable"
    exit 1
fi

archive_aside() {
    local f="$1"
    local base dest
    if [ -e "$f" ]; then
        mkdir -p "$OUT/.precedents"
        base=$(basename "$f")
        dest="$OUT/.precedents/${base}-${STAMP}"
        mv "$f" "$dest"
        echo "archivé : $f -> $dest"
    fi
}

echo "=== cœur : blocfugeur.dll ==="
make -C core shared CC="$MINGW_CC"
DLL="$ROOT/core/build/blocfugeur.dll"
if [ ! -f "$DLL" ]; then
    echo "blocfugeur.dll absent après make shared"
    exit 1
fi

echo "=== client Windows MinGW ==="
BUILD="$ROOT/windows/build"
cmake -S "$ROOT/windows" -B "$BUILD" \
    -DCMAKE_TOOLCHAIN_FILE="$ROOT/windows/mingw64.cmake" \
    -DCMAKE_BUILD_TYPE=Release
cmake --build "$BUILD" --config Release -j"$(nproc 2>/dev/null || echo 2)"

EXE="$BUILD/bin/BlocFugeur3D.exe"
if [ ! -f "$EXE" ]; then
    echo "BlocFugeur3D.exe absent"
    exit 1
fi

mkdir -p "$OUT/.precedents"
archive_aside "$STAGE"
archive_aside "$ZIP"

mkdir -p "$STAGE"
cp "$EXE" "$STAGE/BlocFugeur3D.exe"
cp "$DLL" "$STAGE/blocfugeur.dll"
if [ -f "$ROOT/windows/installer/BlocFugeur3D.iss" ]; then
    cp "$ROOT/windows/installer/BlocFugeur3D.iss" "$STAGE/BlocFugeur3D.iss"
fi
cat > "$STAGE/LISEZMOI.txt" <<'EOF'
Bloc-Fugeur 3D — version Windows 64 bits

Lancer BlocFugeur3D.exe (blocfugeur.dll doit rester dans le même dossier).

Clavier : flèches ou WASD, X / Haut pour tourner, Z pour l'autre sens,
Espace pour la chute, Entrée pour valider, Échap, P (pause), Q (menu).
Souris : boutons cliquables. Tab : focus clavier.

Installeur : compiler windows/installer/BlocFugeur3D.iss avec Inno Setup.
EOF

if command -v zip >/dev/null 2>&1; then
    (cd "$OUT" && zip -qry "$ZIP" "$STAGE_NAME")
else
    echo "zip introuvable : dossier portable seulement ($STAGE)"
    exit 1
fi

echo "dossier portable : $STAGE"
echo "archive : $ZIP"
ls -l "$STAGE/BlocFugeur3D.exe" "$STAGE/blocfugeur.dll" "$ZIP"
