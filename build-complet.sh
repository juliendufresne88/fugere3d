#!/bin/bash
# Construit « Bloc Fugeur 3D.app » (jeu complet : mode Classique/NES + Tetris Guiliam + retouches titre)
# dans macos/staging-complet/.
# Ne touche JAMAIS ~/bf-combined, ~/TetrisGilligan, ni l'app principale.
# Ne lance pas le jeu.
# L'ancien bundle de staging est déplacé dans macos/staging-complet/.precedents/ (jamais écrasé).
set -uo pipefail
cd "$(dirname "$0")"
if [ ! -f core/Makefile ] || [ ! -d macos/Sources/BlocFugeur3D ]; then
    echo "mauvais dossier: $PWD (lancer depuis la racine du dépôt fugere3d)"
    exit 2
fi
# Hors macOS : les tests du cœur restent exécutables ; l'assemblage .app attend Swift/AppKit.
if [ "$(uname -s)" != "Darwin" ]; then
    echo "=== tests du cœur (hôte non-macOS) ==="
    (cd core && make test)
    exit $?
fi
# Option : REEMBARQUER_PONG=1 ./build-complet.sh  → recopie d'abord la dernière WIP Pong 3D (voir reembarquer-pong.sh).
if [ "${REEMBARQUER_PONG:-0}" = "1" ]; then ./reembarquer-pong.sh || exit 1; fi
mkdir -p logs
LOG="logs/build-$(date +%Y%m%d-%H%M%S).log"
APP="macos/staging-complet/Bloc Fugeur 3D.app"
build() {
    set -e
    echo "=== tests du cœur (Bloc-Fugeur + Gilligan) ==="
    (cd core && make test)
    echo "=== tests du module camera-gags ==="
    mkdir -p logs/camgags-build
    swiftc -swift-version 6 -O -module-name CameraGagsTests macos/Sources/BlocFugeur3D/CameraGags/*.swift tests-camera-gags/main.swift -o logs/camgags-build/camera-gags-tests
    ./logs/camgags-build/camera-gags-tests logs/camgags-build
    S=macos/Sources/BlocFugeur3D
    echo "=== tests des sons g3d additionnels (salete + noir, sans remplacement) ==="
    mkdir -p logs/g3d-extras-build
    swiftc -swift-version 5 -O -module-name G3DExtrasTests $S/G3DExtraSounds.swift tests-g3d-extras/main.swift -o logs/g3d-extras-build/g3d-extras-tests -framework AVFoundation -framework QuartzCore
    ./logs/g3d-extras-build/g3d-extras-tests "$PWD/macos/camera-gags-3d-assets" "$PWD/$S/GilliganMode.swift"
    echo "=== tests du secret Pong 3D (5 clics VOIX) ==="
    mkdir -p logs/pong-secret-build
    swiftc -swift-version 6 -O -module-name PongSecretTests $S/PongSecret.swift tests-pong-secret/main.swift -o logs/pong-secret-build/pong-secret-tests
    ./logs/pong-secret-build/pong-secret-tests
    echo "=== tests du curseur de volume et du signal lanceur ==="
    mkdir -p logs/audio-policy-build
    swiftc -swift-version 6 -O -module-name AudioPolicyTests $S/HostAudioPolicy.swift tests-audio-policy/main.swift -o logs/audio-policy-build/audio-policy-tests
    ./logs/audio-policy-build/audio-policy-tests
    echo "=== tests du module audio ==="
    mkdir -p logs/audio-build
    swiftc -swift-version 6 -O -module-name AudioTests $S/Audio/*.swift contrib/audio/Tests/main.swift -o logs/audio-build/tg-audio-tests
    ./logs/audio-build/tg-audio-tests logs/audio-build
    echo "=== tests de la chronologie du jalon D (histoire continue, sans Metal) ==="
    mkdir -p logs/story-build
    swiftc -swift-version 6 -O -module-name StoryTests $S/Globe/GlobeTypes.swift $S/Globe/GlobeIsland.swift $S/Globe/GlobeDirector.swift $S/Globe/GilliganStory.swift $S/Globe/LensWindow.swift $S/Globe/GilliganStoryFX.swift $S/Particules/*.swift \
        $S/PersonnagesV3/*.swift $S/CameraGags/*.swift $S/Audio/*.swift tests-story/main.swift -o logs/story-build/story-tests
    PARTICULES_ASSETS_DIR="$PWD/macos/particules-assets" TG_PERSO_DIR="$PWD/macos/personnages-v3-assets" ./logs/story-build/story-tests
    echo "=== tests de l'intégration ElevenLabs (v1/v2/mix, 120 fichiers, déclencheurs) ==="
    python3 tests-elevenlabs/test_integrer.py | tee logs/eleven-py.log
    BT=$(sed -n "s/^BUNDLE_TEST=//p" logs/eleven-py.log)
    BR=$(sed -n "s/^BUNDLE_TEST_REAL=//p" logs/eleven-py.log)
    mkdir -p logs/eleven-build
    swiftc -swift-version 6 -O -module-name ElevenTests $S/Audio/*.swift tests-elevenlabs/main.swift -o logs/eleven-build/eleven-tests
    ./logs/eleven-build/eleven-tests audio-review "$BT" "$BR"
    for X in "$BT" "$BR"; do
        T=$(dirname "$(dirname "$(dirname "$X")")")
        case "$T" in /tmp/tmp*|/var/folders/*/tmp*) rm -rf "$T";; esac
    done
    echo "=== tests du module éclairage ==="
    mkdir -p logs/eclairage-build
    swiftc -swift-version 6 -O -module-name EclairageTests $S/Eclairage/EclairageTypes.swift $S/Eclairage/EclairageModele.swift $S/Eclairage/EclairageShaders.swift $S/Eclairage/EclairageGPU.swift contrib/eclairage/Tests/main.swift -o logs/eclairage-build/eclairage-tests -framework Metal -framework MetalKit -framework AppKit -framework QuartzCore -framework ImageIO -framework CoreGraphics
    (cd logs/eclairage-build && ./eclairage-tests scene-essai)
    echo "=== tests du module camera-gags-3d v3 ==="
    CLTF=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
    CLTL=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
    (cd contrib/camera-gags-3d/v3 && swift test --scratch-path "$OLDPWD/logs/gags3d-v3-build" --disable-xctest --enable-swift-testing -Xswiftc -F -Xswiftc "$CLTF" -Xlinker -F -Xlinker "$CLTF" -Xlinker -rpath -Xlinker "$CLTF" -Xlinker -rpath -Xlinker "$CLTL" 2>&1 | tee "$OLDPWD/logs/gags3d-tests.log" | grep -E "Test run with|error|failed" )
    grep -qE "Test run with [0-9]+ tests? .*passed" logs/gags3d-tests.log
    echo "=== tests du module feuilles tropicales ==="
    mkdir -p logs/feuilles-build
    FEU_BANC=()
    for f in "$S"/Feuilles/*.swift; do
        case "$(basename "$f")" in
            FeuillesPosees.swift|FeuillesPoseesIle.swift|FeuillesContours.swift) continue ;;
        esac
        FEU_BANC+=("$f")
    done
    swiftc -swift-version 5 -O -module-name FeuBanc "${FEU_BANC[@]}" contrib/feuilles/harness/main.swift -o logs/feuilles-build/feu-banc
    ./logs/feuilles-build/feu-banc contrib/feuilles/harness/fond-plage.png logs/feuilles-build/captures
    echo "=== textures story : toutes en 1024×1024 ==="
    for f in macos/globe-assets/story/*.jpg; do
        wh=$(sips -g pixelWidth -g pixelHeight "$f" | awk "/pixel/{printf \"%s \", \$2}")
        [ "$wh" = "1024 1024 " ] || { echo "texture $f : $wh (attendu 1024 1024)"; exit 1; }
    done; echo "20 textures OK"
    echo "=== selftest personnages v3.2 ==="
    (cd contrib/personnages/v3.2 && swift run -c release --scratch-path "$OLDPWD/logs/personnages-v32-build" selftest-v3 "$PWD/Resources")
    echo "=== swift build -c release ==="
    swift build -c release --product BlocFugeur3D
    mkdir -p macos/staging-complet/.precedents
    if [ -e "$APP" ]; then
        mv "$APP" "macos/staging-complet/.precedents/Bloc Fugeur 3D-$(date +%Y%m%d-%H%M%S).app"
    fi
    mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/gilligan"
    cp .build/release/BlocFugeur3D "$APP/Contents/MacOS/Bloc-Fugeur-3D"
    cp macos/Info.plist "$APP/Contents/Info.plist"
    cp -c -R macos/music macos/music-v4 "$APP/Contents/Resources/"
    mkdir -p "$APP/Contents/Resources/voices"; cp -f macos/voices/*.mp3 "$APP/Contents/Resources/voices/" 2>/dev/null || true
    if [ -f intro-blocfugeur-20s.mp4 ]; then
        cp -f intro-blocfugeur-20s.mp4 "$APP/Contents/Resources/intro.mp4"
        cp -f intro-blocfugeur-20s.mp4 "$APP/Contents/Resources/intro-blocfugeur-20s.mp4"
    fi
    cp -f macos/sounds/intro-guitar-note.wav "$APP/Contents/Resources/intro-guitar-note.wav" 2>/dev/null || true
    cp -f macos/gilligan-assets/*.wav "$APP/Contents/Resources/gilligan/"
    cp -f macos/gilligan-assets/*.json "$APP/Contents/Resources/gilligan/" 2>/dev/null || true
    cp -f macos/gilligan-assets/*.md "$APP/Contents/Resources/gilligan/" 2>/dev/null || true
    cp -f macos/gilligan-assets/*.jpg "$APP/Contents/Resources/gilligan/" 2>/dev/null || true
    mkdir -p "$APP/Contents/Resources/globe"; cp -f macos/globe-assets/*.* "$APP/Contents/Resources/globe/"; cp -R macos/globe-assets/story "$APP/Contents/Resources/globe/"
    mkdir -p "$APP/Contents/Resources/personnages"
    cp -f macos/personnages-v3-assets/personnages/*.{tgm,png,json} "$APP/Contents/Resources/personnages/"
    mkdir -p "$APP/Contents/Resources/particules"; cp -f macos/particules-assets/* "$APP/Contents/Resources/particules/"
    mkdir -p "$APP/Contents/Resources/vfx"; cp -R macos/vfx-assets/. "$APP/Contents/Resources/vfx/"
    mkdir -p "$APP/Contents/Resources/camera-gags-3d"; cp -f macos/camera-gags-3d-assets/* "$APP/Contents/Resources/camera-gags-3d/"
    python3 tools-gilligan/elevenlabs-integrer.py --review audio-review --app "$APP" || { echo "ElevenLabs : copie échouée"; exit 1; }
    if [ -d "macos/pong3d-embarque/Pong 3D.app" ]; then
        mkdir -p "$APP/Contents/Resources/Pong3D"
        cp -R "macos/pong3d-embarque/Pong 3D.app" "$APP/Contents/Resources/Pong3D/"
        ./logs/pong-secret-build/pong-secret-tests "$PWD/$APP/Contents/Resources"
    elif [ "${BF_REQUIRE_PONG:-0}" = "1" ]; then
        echo "Pong 3D embarqué absent : macos/pong3d-embarque/Pong 3D.app"; exit 1
    else
        echo "Pong 3D embarqué absent : le secret VOIX restera inactif tant que l'app n'est pas réembarquée."
    fi
    chmod +x "$APP/Contents/MacOS/Bloc-Fugeur-3D"
    if command -v codesign >/dev/null 2>&1; then
        if [ -d "$APP/Contents/Resources/Pong3D/Pong 3D.app" ]; then
            codesign --force --sign - "$APP/Contents/Resources/Pong3D/Pong 3D.app"
        fi
        codesign --force --deep --sign - "$APP"
        codesign --verify --deep --strict "$APP"
        echo "Signature ad hoc OK"
    fi
    echo "Application prête : $PWD/$APP"
    if [ "${BF_PACK:-0}" = "1" ]; then
        ./pack-mac.sh "$APP"
    fi
}
( build ) 2>&1 | tee "$LOG"
rc=${PIPESTATUS[0]}
echo "BUILD_EXIT=$rc" | tee -a "$LOG"
ln -sfn "$(basename "$LOG")" logs/last-build.log
exit "$rc"
