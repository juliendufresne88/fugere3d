#!/bin/bash
# Copie : préférer ../build-complet.sh pour le jeu complet.
# STAGING : construit dans macos/staging-slogan (ne touche pas au .app principal en cours de jeu).
# Ne touche PAS macos/Bloc Fugère 3D.app (ancien aperçu).
set -euo pipefail
cd "$(dirname "$0")/.."
# Construit uniquement dans cette copie (~/BlocFugere3D-retouches-20261130).
# Ne touche jamais ~/bf-combined ni l'app principale.
APP="macos/staging-retouches/Bloc Fugère 3D.app"
swift build -c release --product BlocFugeur3D
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/BlocFugeur3D "$APP/Contents/MacOS/Bloc-Fugere-3D"
cp macos/Info.plist "$APP/Contents/Info.plist"
if [ -d macos/music ]; then
    mkdir -p "$APP/Contents/Resources/music"
    cp -R macos/music/. "$APP/Contents/Resources/music/" 2>/dev/null || true
fi
if [ -d macos/music-v4 ]; then
    mkdir -p "$APP/Contents/Resources/music-v4"
    cp -R macos/music-v4/. "$APP/Contents/Resources/music-v4/" 2>/dev/null || true
fi
chmod +x "$APP/Contents/MacOS/Bloc-Fugere-3D"
# Intro : nouvelle version si prête, sinon l'actuelle du dépôt.
if [ -f /tmp/intro-blocfugere-20s.mp4 ]; then
    # only use /tmp if it's newer and a complete remake — caller copies after success
    :
fi
INTRO=""
if [ -f intro-blocfugere-20s.mp4 ]; then INTRO="intro-blocfugere-20s.mp4"
elif [ -f macos/intro-blocfugere-20s.mp4 ]; then INTRO="macos/intro-blocfugere-20s.mp4"
elif [ -f intro-blocfugeur-20s.mp4 ]; then INTRO="intro-blocfugeur-20s.mp4"
elif [ -f macos/intro-blocfugeur-20s.mp4 ]; then INTRO="macos/intro-blocfugeur-20s.mp4"
fi
if [ -n "$INTRO" ]; then
    cp -f "$INTRO" "$APP/Contents/Resources/intro-blocfugere-20s.mp4"
    cp -f "$INTRO" "$APP/Contents/Resources/intro.mp4"
fi
if [ -d macos/voices ]; then
    mkdir -p "$APP/Contents/Resources/voices"
    cp -f macos/voices/*.mp3 "$APP/Contents/Resources/voices/" 2>/dev/null || true
    cp -f macos/voices/manifest_voix_fugere3d.json "$APP/Contents/Resources/voices/" 2>/dev/null || true
fi
if [ -d assets/audio/sfx ]; then
    mkdir -p "$APP/Contents/Resources/sfx"
    cp -R assets/audio/sfx/. "$APP/Contents/Resources/sfx/"
fi
if [ -f macos/sounds/intro-guitar-note.wav ]; then
    cp -f macos/sounds/intro-guitar-note.wav "$APP/Contents/Resources/intro-guitar-note.wav"
fi
if [ -d macos/vfx-assets ]; then
    mkdir -p "$APP/Contents/Resources/vfx"
    cp -R macos/vfx-assets/. "$APP/Contents/Resources/vfx/"
fi
echo "Application prête : $APP"
