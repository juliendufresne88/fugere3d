#!/bin/bash
# Compile les quatre jeux Linux. Pas de cmake.
set -euo pipefail
cd "$(dirname "$0")"
need() {
    command -v "$1" >/dev/null 2>&1 || { echo "outil manquant : $1"; exit 1; }
}
need gcc
need make
if ! pkg-config --exists sdl2 2>/dev/null && ! command -v sdl2-config >/dev/null 2>&1; then
    echo "SDL2 introuvable. Sur CachyOS / Arch : sudo pacman -S --needed gcc make pkgconf sdl2-compat mesa libglvnd wayland"
    exit 1
fi
make -C pong3d
make
mkdir -p build/fonts build/globe-assets build/vfx-assets/cc0/jangafx build/sounds build/voices build/assets/audio/sfx
if [ -f ../macos/sounds/intro-guitar-note.wav ]; then
    cp -f ../macos/sounds/intro-guitar-note.wav build/sounds/intro-guitar-note.wav
    cp -f ../macos/sounds/intro-guitar-note.wav build/intro-guitar-note.wav
fi
cp -f fonts/LiberationSans-Regular.ttf fonts/LiberationSans-Bold.ttf fonts/OFL.txt build/fonts/
cp -f pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf build/
cp -f pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf build/fonts/
cp -f ../macos/globe-assets/earth_albedo_4096.jpg ../macos/globe-assets/earth_clouds_2048.png build/globe-assets/
cp -f ../macos/vfx-assets/cc0/jangafx/chimney-smoke-flipbook.png ../macos/vfx-assets/cc0/jangafx/simple-fire-flipbook.png build/vfx-assets/cc0/jangafx/
if [ -d ../macos/voices ]; then
    cp -f ../macos/voices/*.mp3 build/voices/ 2>/dev/null || true
fi
if [ -d ../assets/audio/sfx ]; then
    cp -R ../assets/audio/sfx/. build/assets/audio/sfx/
fi
echo "Binaires :"
ls -l build/bloc-fugeur-3d build/pong-3d build/nibbles-3d build/tetris-gilligan
