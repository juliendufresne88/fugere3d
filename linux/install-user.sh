#!/bin/bash
# Installation utilisateur pour CachyOS / Arch.
# Pose les quatre jeux et leurs icônes de bureau, sans root.
# Ne supprime rien : une ancienne installation est déplacée dans .precedents/.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"

echo "Paquets Arch / CachyOS nécessaires :"
cat PAQUETS-ARCH.txt
echo

if [ "${1:-}" = "--paquets" ]; then
    exit 0
fi

./build-linux.sh

PREFIX="${PREFIX:-$HOME/.local}"
APPDIR="$PREFIX/share/krackhead-productions"
BINDIR="$PREFIX/bin"
STAMP=$(date +%Y%m%d-%H%M%S)

archive_aside() {
    local f="$1"
    if [ -e "$f" ]; then
        mkdir -p "$APPDIR/.precedents"
        mv "$f" "$APPDIR/.precedents/$(basename "$f")-$STAMP"
        echo "archivé : $f"
    fi
}

mkdir -p "$APPDIR/bin" "$APPDIR/fonts" "$APPDIR/icons" "$BINDIR"

for bin in bloc-fugere-3d pong-3d nibbles-3d tetris-gilligan; do
    archive_aside "$APPDIR/bin/$bin"
    cp -f "build/$bin" "$APPDIR/bin/$bin"
    chmod +x "$APPDIR/bin/$bin"
    ln -sfn "$APPDIR/bin/$bin" "$BINDIR/$bin"
done
mkdir -p "$APPDIR/bin/fonts" "$APPDIR/bin/globe-assets" "$APPDIR/bin/vfx-assets/cc0/jangafx"
cp -f fonts/LiberationSans-Regular.ttf fonts/LiberationSans-Bold.ttf fonts/OFL.txt "$APPDIR/bin/fonts/"
cp -f pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf "$APPDIR/bin/"
cp -f pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf "$APPDIR/bin/fonts/"
cp -f pong3d/fonts/OFL-Audiowide.txt pong3d/fonts/OFL-Exo2.txt "$APPDIR/bin/fonts/"
cp -f ../macos/globe-assets/earth_albedo_4096.jpg ../macos/globe-assets/earth_clouds_2048.png "$APPDIR/bin/globe-assets/"
cp -f ../macos/vfx-assets/cc0/jangafx/chimney-smoke-flipbook.png ../macos/vfx-assets/cc0/jangafx/simple-fire-flipbook.png "$APPDIR/bin/vfx-assets/cc0/jangafx/"
cp -f icons/icone-blocfugere-1024.png "$APPDIR/icons/bloc-fugere-3d.png"
cp -f icons/icone-pong-1024.png "$APPDIR/icons/pong-3d.png"
cp -f icons/icone-nibbles-1024.png "$APPDIR/icons/nibbles-3d.png"
cp -f icons/icone-gilligan-1024.png "$APPDIR/icons/tetris-gilligan.png"

# Le binaire installé cherche voices/ et assets/audio/sfx/ à côté de lui.
mkdir -p "$APPDIR/bin/voices" "$APPDIR/bin/assets/audio/sfx" "$APPDIR/bin/sounds"
if [ -d build/voices ]; then
    cp -f build/voices/*.mp3 "$APPDIR/bin/voices/" 2>/dev/null || true
elif [ -d ../macos/voices ]; then
    cp -f ../macos/voices/*.mp3 "$APPDIR/bin/voices/" 2>/dev/null || true
fi
if [ -d build/assets/audio/sfx ]; then
    cp -R build/assets/audio/sfx/. "$APPDIR/bin/assets/audio/sfx/"
elif [ -d ../assets/audio/sfx ]; then
    cp -R ../assets/audio/sfx/. "$APPDIR/bin/assets/audio/sfx/"
fi
if [ -f build/sounds/intro-guitar-note.wav ]; then
    cp -f build/sounds/intro-guitar-note.wav "$APPDIR/bin/sounds/intro-guitar-note.wav"
    cp -f build/sounds/intro-guitar-note.wav "$APPDIR/bin/intro-guitar-note.wav"
elif [ -f ../macos/sounds/intro-guitar-note.wav ]; then
    cp -f ../macos/sounds/intro-guitar-note.wav "$APPDIR/bin/sounds/intro-guitar-note.wav"
    cp -f ../macos/sounds/intro-guitar-note.wav "$APPDIR/bin/intro-guitar-note.wav"
fi

# Bureau de Julien : /home/julien/Bureau. Sinon Bureau, sinon Desktop.
if [ -n "${BUREAU:-}" ]; then
    DESK="$BUREAU"
elif [ "$HOME" = "/home/julien" ] || [ -d "/home/julien/Bureau" ]; then
    DESK="/home/julien/Bureau"
elif [ -d "$HOME/Bureau" ]; then
    DESK="$HOME/Bureau"
elif [ -d "$HOME/Desktop" ]; then
    DESK="$HOME/Desktop"
else
    DESK="$HOME/Bureau"
fi
mkdir -p "$DESK" "$HOME/.local/share/applications" "$HOME/.local/share/icons"

write_desktop() {
    local id="$1" name="$2" comment="$3"
    local dest_desk="$DESK/${name}.desktop"
    local dest_app="$HOME/.local/share/applications/${id}.desktop"
    local body
    body=$(cat <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=$name
Comment=$comment
Exec=$APPDIR/bin/$id
Icon=$APPDIR/icons/$id.png
Path=$APPDIR/bin
Terminal=false
Categories=Game;
StartupNotify=true
EOF
)
    if [ -e "$dest_desk" ]; then
        mkdir -p "$DESK/.precedents"
        mv "$dest_desk" "$DESK/.precedents/$(basename "$dest_desk")-$STAMP"
    fi
    printf '%s\n' "$body" > "$dest_desk"
    chmod +x "$dest_desk"
    printf '%s\n' "$body" > "$dest_app"
    chmod +x "$dest_app"
    echo "icône de bureau : $dest_desk"
}

write_desktop bloc-fugere-3d "Bloc Fugère 3D" "Bloc Fugère 3D — Krackhead Productions"
# Ancien nom de binaire : lien de compatibilité, sans supprimer une installation précédente.
# ln -sfn ne remplace qu'un lien symbolique existant, jamais un vrai fichier.
compat_link="$BINDIR/bloc-fugeur-3d"
if [ -L "$compat_link" ] || [ ! -e "$compat_link" ]; then
    ln -sfn "$APPDIR/bin/bloc-fugere-3d" "$compat_link"
else
    echo "install-user.sh : $compat_link existe et n'est pas un lien symbolique ; le lien de compatibilité n'a pas été créé." >&2
fi
write_desktop pong-3d "Pong 3D" "Pong 3D — Krackhead Productions"
write_desktop nibbles-3d "Nibbles 3D" "Nibbles 3D — Krackhead Productions"
write_desktop tetris-gilligan "Tetris Gilligan" "Tetris Gilligan — Krackhead Productions"

echo
echo "Installé dans $APPDIR"
echo "Lanceurs : $BINDIR"
echo "Bureau : $DESK"
echo "Dans Bloc Fugère 3D, Pong 3D, Nibbles 3D et Tetris Gilligan restent secrets :"
echo "cinq clics sur VOIX ou MUSIQUE ouvrent la salle secrète."
