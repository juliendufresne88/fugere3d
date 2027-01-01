#!/bin/bash
# Compile blocfugeur.dll + BlocFugeur3D.exe, assemble un dossier portable
# et produit dist/Bloc-Fugere-3D-win64.zip.
# Non destructif : toute livraison déjà présente est déplacée dans dist/.precedents/.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$ROOT/dist"
STAGE_NAME="Bloc-Fugere-3D-win64"
STAGE="$OUT/$STAGE_NAME"
ZIP="$OUT/$STAGE_NAME.zip"
MINGW_CC="${MINGW_CC:-x86_64-w64-mingw32-gcc}"
ALLOW_MISSING_MUSIC=0
if [ "${BF_ALLOW_MISSING_MUSIC:-0}" = "1" ]; then
    ALLOW_MISSING_MUSIC=1
fi

usage() {
    echo "Usage : windows/pack-windows.sh [--allow-missing-music]"
    echo "  défaut                 paquet strict : échoue si un FLAC attendu manque"
    echo "  --allow-missing-music  développement seulement : avertit et continue"
    echo "  BF_ALLOW_MISSING_MUSIC=1  équivalent du drapeau"
}

for arg in "$@"; do
    case "$arg" in
        --allow-missing-music) ALLOW_MISSING_MUSIC=1 ;;
        -h|--help) usage; exit 0 ;;
        *)
            echo "option inconnue : $arg" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [ "$ALLOW_MISSING_MUSIC" = "1" ]; then
    export BF_ALLOW_MISSING_MUSIC=1
else
    unset BF_ALLOW_MISSING_MUSIC || true
fi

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
CMAKE_MUSIC_ARGS=()
if [ "$ALLOW_MISSING_MUSIC" = "1" ]; then
    CMAKE_MUSIC_ARGS+=(-DBF_ALLOW_MISSING_MUSIC=ON)
else
    CMAKE_MUSIC_ARGS+=(-DBF_ALLOW_MISSING_MUSIC=OFF)
fi
cmake -S "$ROOT/windows" -B "$BUILD" \
    -DCMAKE_TOOLCHAIN_FILE="$ROOT/windows/mingw64.cmake" \
    -DCMAKE_BUILD_TYPE=Release \
    "${CMAKE_MUSIC_ARGS[@]}"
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
mkdir -p "$STAGE/fonts" "$STAGE/voices" "$STAGE/assets/audio/sfx"
cp -f "$ROOT/macos/voices/"*.mp3 "$STAGE/voices/"
if [ -f "$ROOT/macos/voices/manifest_voix_fugere3d.json" ]; then
    cp -f "$ROOT/macos/voices/manifest_voix_fugere3d.json" "$STAGE/voices/"
fi
cp -R "$ROOT/assets/audio/sfx/." "$STAGE/assets/audio/sfx/"
cp "$ROOT/windows/fonts/LiberationSans-Regular.ttf" "$STAGE/LiberationSans-Regular.ttf"
cp "$ROOT/windows/fonts/LiberationSans-Bold.ttf" "$STAGE/LiberationSans-Bold.ttf"
if [ -f "$ROOT/windows/fonts/LICENSE-Liberation.txt" ]; then
    cp "$ROOT/windows/fonts/LICENSE-Liberation.txt" "$STAGE/LICENSE-Liberation.txt"
fi
if [ -f "$ROOT/windows/installer/BlocFugeur3D.iss" ]; then
    cp "$ROOT/windows/installer/BlocFugeur3D.iss" "$STAGE/BlocFugeur3D.iss"
fi
mkdir -p "$STAGE/fonts"
cp "$ROOT/windows/fonts/LiberationSans-Regular.ttf" "$STAGE/fonts/"
cp "$ROOT/windows/fonts/LiberationSans-Bold.ttf" "$STAGE/fonts/"
cp "$ROOT/windows/fonts/OFL.txt" "$STAGE/fonts/"
if [ -f "$ROOT/macos/sounds/intro-guitar-note.wav" ]; then
    mkdir -p "$STAGE/sounds"
    cp -f "$ROOT/macos/sounds/intro-guitar-note.wav" "$STAGE/sounds/intro-guitar-note.wav"
    cp -f "$ROOT/macos/sounds/intro-guitar-note.wav" "$STAGE/intro-guitar-note.wav"
fi
if [ -d "$ROOT/macos/voices" ]; then
    mkdir -p "$STAGE/voices"
    cp -f "$ROOT/macos/voices/"*.mp3 "$STAGE/voices/" 2>/dev/null || true
    cp -f "$ROOT/macos/voices/"*.wav "$STAGE/voices/" 2>/dev/null || true
    cp -f "$ROOT/macos/voices/"*.m4a "$STAGE/voices/" 2>/dev/null || true
    cp -f "$ROOT/macos/voices/"*.flac "$STAGE/voices/" 2>/dev/null || true
fi
# Musique fichier : BlocFugeur3D.exe lit music/ et music-v4/ à côté de l'exe.
# Sous-dossiers korobeiniki/ et fee-dragee/ conservés. Lots macos/* hors Git.
copy_music_tree() {
    local src="$1"
    local dest="$2"
    if [ -d "$src" ]; then
        mkdir -p "$dest"
        cp -R "$src"/. "$dest"/
        echo "musique copiée : $src -> $dest"
    fi
}
copy_music_tree "$ROOT/macos/music" "$STAGE/music"
copy_music_tree "$ROOT/windows/music" "$STAGE/music"
copy_music_tree "$ROOT/macos/music-v4" "$STAGE/music-v4"
copy_music_tree "$ROOT/windows/music-v4" "$STAGE/music-v4"
# Même arborescence à côté de l'exe compilé (windows/build/bin).
copy_music_tree "$ROOT/macos/music" "$BUILD/bin/music"
copy_music_tree "$ROOT/windows/music" "$BUILD/bin/music"
copy_music_tree "$ROOT/macos/music-v4" "$BUILD/bin/music-v4"
copy_music_tree "$ROOT/windows/music-v4" "$BUILD/bin/music-v4"
# Contrôle du dossier portable : 96 FLAC v3 + 96 FLAC v4 + 13 FLAC hérités.
STAGE_CHECK=(--dest "$STAGE")
BIN_CHECK=(--dest "$BUILD/bin")
if [ "$ALLOW_MISSING_MUSIC" = "1" ]; then
    STAGE_CHECK+=(--allow-missing-music)
    BIN_CHECK+=(--allow-missing-music)
fi
if ! python3 "$ROOT/windows/check_music_win.py" "${STAGE_CHECK[@]}"; then
    echo "pack-windows.sh : paquet strict refusé, musique FLAC incomplète" >&2
    exit 1
fi
if ! python3 "$ROOT/windows/check_music_win.py" "${BIN_CHECK[@]}"; then
    echo "pack-windows.sh : windows/build/bin incomplet" >&2
    exit 1
fi
cat > "$STAGE/LISEZMOI.txt" <<'EOF'
Bloc Fugère 3D — version Windows 64 bits
Krackhead Productions

Lancer BlocFugeur3D.exe (blocfugeur.dll doit rester dans le même dossier).
Au démarrage : générique de glace (Krackhead Productions, puis Bloc Fugère 3D),
note de guitare à l'assemblage. Une touche ou un clic passe le générique.
BF_SKIP_INTRO=1 saute le générique.

Clavier : flèches ou WASD, X / Haut pour tourner, Z pour l'autre sens,
Espace pour la chute, Entrée pour valider, Échap, P (pause), Q (menu),
M (musique oui/non). Volume et sourdine : options, ou volume à 0.
F11 ou Alt+Entrée : plein écran / fenêtré.
Manette Xbox / XInput : D-pad ou stick gauche (répétition dans les menus),
A / B rotation en partie (valider / retour au menu), X ou LB réserve
(le cœur NES ignore encore BF_KEY_HOLD), RT / RB / haut chute rapide,
Start pause, Y musique.
Souris : boutons cliquables. Tab : focus clavier.
Audio : XAudio2. Si music/ contient des boucles, elles jouent ; sinon la
puce procédurale du cœur. Effets : WAV dans assets/audio/sfx ; fichier
manquant, repli synthèse du cœur. Voix : voices/{personnage}_{intro|quip|over}_{index}.mp3
(aussi .wav, .m4a, .flac), sinon SAPI français. 52 clips.
En pause, la sortie est coupée.
Police : Liberation Sans (fonts/), licence OFL dans fonts/OFL.txt.
Easter egg : taper FUGERE ou JOUAL pour le commentateur de chantier.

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
