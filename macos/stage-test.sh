#!/bin/bash
# Construit une copie de TEST séparée (ne touche pas "Bloc Fugère 3D.app") et capture hors écran.
set -euo pipefail
cd "$(dirname "$0")/.."
INTRO=""
if [ -f intro-blocfugere-20s.mp4 ]; then INTRO="intro-blocfugere-20s.mp4"
elif [ -f macos/intro-blocfugere-20s.mp4 ]; then INTRO="macos/intro-blocfugere-20s.mp4"
elif [ -f intro-blocfugeur-20s.mp4 ]; then INTRO="intro-blocfugeur-20s.mp4"
elif [ -f macos/intro-blocfugeur-20s.mp4 ]; then INTRO="macos/intro-blocfugeur-20s.mp4"
fi
if [ -z "$INTRO" ]; then
    echo "stage-test.sh : aucune vidéo d'intro trouvée (cherché intro-blocfugere-20s.mp4, macos/intro-blocfugere-20s.mp4, intro-blocfugeur-20s.mp4, macos/intro-blocfugeur-20s.mp4)." >&2
    exit 1
fi
TAG="${1:-$(date +%Y%m%d-%H%M%S)}"
swift build -c release --product BlocFugeur3D 2>&1 | tail -3
DIR="macos/staging-finish-$TAG"
APP="$DIR/Bloc Fugère 3D Staging.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/BlocFugeur3D "$APP/Contents/MacOS/Bloc-Fugere-3D-Staging"
sed 's#<string>Bloc-Fugere-3D</string>#<string>Bloc-Fugere-3D-Staging</string>#' macos/Info.plist > "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ca.krackhead.blocfugere3d.staging" "$APP/Contents/Info.plist" 2>/dev/null || true
cp -c -R macos/music macos/music-v4 "$APP/Contents/Resources/"  # clone APFS, pas d espace disque en plus
mkdir -p "$APP/Contents/Resources/voices"; cp -f macos/voices/*.mp3 "$APP/Contents/Resources/voices/"
if [ -d assets/audio/sfx ]; then mkdir -p "$APP/Contents/Resources/sfx"; cp -R assets/audio/sfx/. "$APP/Contents/Resources/sfx/"; fi
cp -f "$INTRO" "$APP/Contents/Resources/intro.mp4"
cp -f "$INTRO" "$APP/Contents/Resources/intro-blocfugere-20s.mp4"
if [ -d macos/vfx-assets ]; then mkdir -p "$APP/Contents/Resources/vfx"; cp -R macos/vfx-assets/. "$APP/Contents/Resources/vfx/"; fi
CAP="$PWD/$DIR/captures"
rm -rf "$CAP"; mkdir -p "$CAP"
BF_STAGING_CAPTURE="$CAP" "$APP/Contents/MacOS/Bloc-Fugere-3D-Staging" > "$DIR/run.log" 2>&1 &
P=$!
for i in $(seq 1 40); do kill -0 $P 2>/dev/null || break; sleep 0.5; done
kill -0 $P 2>/dev/null && { echo "staging still running, stopping test pid $P"; kill $P; }
ls -la "$CAP"
