#!/bin/bash
# Construit « Bloc Fugère 3D.app » (jeu complet : mode Classique/NES + Tetris Gilligan + retouches titre)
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
# Usage : ./build-complet.sh [--strict]
#   --strict  interrompt le build si macos/music, macos/music-v4 ou Pong 3D.app manquent.
#   défaut    diagnostic clair + poursuite en mode dégradé (puce procédurale, secret Pong inactif).
STRICT=0
for arg in "$@"; do
    case "$arg" in
        --strict) STRICT=1 ;;
        -h|--help)
            echo "Usage : ./build-complet.sh [--strict]"
            echo "  --strict  bloque si la musique v3/v4 ou Pong 3D embarqué manquent."
            echo "  défaut    mode dégradé avec diagnostic (voir macos/ASSETS-AUDIOVISUEL.md)."
            exit 0
            ;;
        *) echo "option inconnue : $arg (attendu --strict)"; exit 2 ;;
    esac
done
PONG_BUNDLE_ID_ATTENDU="ca.krackhead.pong3d.embedded"
PONG_EMB_DIR="${PONG_EMB_DIR:-macos/pong3d-embarque}"

normaliser_chemin() {
    local p="$1"
    local reste="$1"
    [ -n "$p" ] || { printf '\n'; return; }
    while [ "${reste#/}" != "$reste" ]; do
        reste="${reste#/}"
    done
    if [ -z "$reste" ]; then
        printf '/\n'
        return
    fi
    while [ "$p" != "/" ] && [ "${p%/}" != "$p" ]; do
        p="${p%/}"
    done
    case "$p" in
        //*)
            while [ "${p#//}" != "$p" ]; do
                p="/${p#//}"
            done
            ;;
    esac
    printf '%s\n' "$p"
}

joindre_chemin() {
    local base="$1"
    local nom="$2"
    if [ "$base" = "/" ]; then
        printf '/%s\n' "$nom"
    else
        printf '%s/%s\n' "$base" "$nom"
    fi
}

parent_chemin() {
    local p="$1"
    p=$(normaliser_chemin "$p")
    if [ "$p" = "/" ]; then
        printf '/\n'
        return
    fi
    p="${p%/*}"
    [ -n "$p" ] || p="/"
    normaliser_chemin "$p"
}

chemin_est_sous() {
    local enfant="$1"
    local parent="$2"
    [ "$enfant" = "$parent" ] && return 1
    if [ "$parent" = "/" ]; then
        case "$enfant" in
            /*) return 0 ;;
        esac
        return 1
    fi
    case "$enfant" in
        "$parent"/*) return 0 ;;
    esac
    return 1
}

# Résout sans python3 ni realpath. Chaque lien est suivi avant d'appliquer ...
# LIENS_SUIVIS est global pour cette résolution : il ne repart pas à zéro en récursion.
resoudre_sans_outil() {
    local cible="$1"
    local abs reste comp candidat lien resolu
    case "$cible" in
        /*) abs=$(normaliser_chemin "$cible") ;;
        *) abs=$(normaliser_chemin "$(pwd -P)/$cible") ;;
    esac
    resolu="/"
    reste="${abs#/}"
    while [ -n "$reste" ]; do
        comp="${reste%%/*}"
        if [ "$reste" = "$comp" ]; then
            reste=""
        else
            reste="${reste#*/}"
        fi
        [ -n "$comp" ] || continue
        [ "$comp" = "." ] && continue
        if [ "$comp" = ".." ]; then
            resolu=$(parent_chemin "$resolu")
            continue
        fi
        candidat=$(joindre_chemin "$resolu" "$comp")
        if [ -L "$candidat" ]; then
            LIENS_SUIVIS=$((LIENS_SUIVIS + 1))
            [ "$LIENS_SUIVIS" -le 40 ] || return 1
            lien=$(readlink "$candidat") || return 1
            case "$lien" in
                /*) resolu=$(resoudre_sans_outil "$lien") || return 1 ;;
                *) resolu=$(resoudre_sans_outil "$(joindre_chemin "$(parent_chemin "$candidat")" "$lien")") || return 1 ;;
            esac
            continue
        fi
        if [ -d "$candidat" ]; then
            resolu=$(cd -P -- "$candidat" && pwd -P) || return 1
            resolu=$(normaliser_chemin "$resolu")
            continue
        fi
        resolu="$candidat"
    done
    normaliser_chemin "$resolu"
}

chemin_reel() {
    local cible="$1"
    local resolu=""
    if command -v python3 >/dev/null 2>&1; then
        resolu=$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$cible" 2>/dev/null) || resolu=""
    fi
    if [ -z "$resolu" ] && command -v realpath >/dev/null 2>&1; then
        resolu=$(realpath -- "$cible" 2>/dev/null) || resolu=""
    fi
    if [ -z "$resolu" ]; then
        LIENS_SUIVIS=0
        resolu=$(resoudre_sans_outil "$cible") || resolu=""
    fi
    if [ -z "$resolu" ]; then
        return 1
    fi
    normaliser_chemin "$resolu"
}

if ! PONG_EMB_DIR_REEL=$(chemin_reel "$PONG_EMB_DIR"); then
    echo "PONG_EMB_DIR refuse : impossible de résoudre la cible ($PONG_EMB_DIR)."
    exit 1
fi
if [ "$PONG_EMB_DIR_REEL" = "/" ]; then
    echo "PONG_EMB_DIR refuse : la cible résolue est la racine du système de fichiers (/)."
    exit 1
fi
PONG_WIP_SRC="${PONG_WIP_SRC:-$HOME/Pong3D/macos/wip/Pong 3D WIP.app}"
if ! SRC_REEL=$(chemin_reel "$PONG_WIP_SRC"); then
    echo "PONG_EMB_DIR refuse : impossible de résoudre la source ($PONG_WIP_SRC)."
    exit 1
fi
if [ "$PONG_EMB_DIR_REEL" = "$SRC_REEL" ] || chemin_est_sous "$PONG_EMB_DIR_REEL" "$SRC_REEL" || chemin_est_sous "$SRC_REEL" "$PONG_EMB_DIR_REEL"; then
    echo "PONG_EMB_DIR refuse : la cible résolue recoupe la source ($PONG_EMB_DIR_REEL)."
    exit 1
fi
PONG_EMB_APP="$PONG_EMB_DIR/Pong 3D.app"

lire_cfbundleidentifier() {
    local plist="$1" id=""
    if [ ! -f "$plist" ]; then
        echo "Info.plist introuvable : $plist" >&2
        return 1
    fi
    if command -v plutil >/dev/null 2>&1; then
        id=$(plutil -extract CFBundleIdentifier raw "$plist") || return 1
    elif [ -x /usr/libexec/PlistBuddy ]; then
        id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$plist") || return 1
    elif command -v python3 >/dev/null 2>&1; then
        id=$(python3 - "$plist" <<'PY'
import plistlib, sys
try:
    with open(sys.argv[1], "rb") as fh:
        data = plistlib.load(fh)
except Exception as exc:
    print(f"Info.plist illisible : {exc}", file=sys.stderr)
    sys.exit(1)
value = data.get("CFBundleIdentifier")
if not isinstance(value, str) or not value:
    print("CFBundleIdentifier absent ou invalide", file=sys.stderr)
    sys.exit(1)
print(value)
PY
) || return 1
    else
        echo "impossible de lire Info.plist : plutil, PlistBuddy et python3 absents" >&2
        return 1
    fi
    printf '%s\n' "$id"
}

# Échoue si l'app embarquée est présente mais n'a pas exactement ca.krackhead.pong3d.embedded.
verifier_identifiant_pong_embarque() {
    local plist="$PONG_EMB_APP/Contents/Info.plist"
    local obtenu=""
    if [ ! -d "$PONG_EMB_APP" ]; then
        return 0
    fi
    if ! obtenu=$(lire_cfbundleidentifier "$plist"); then
        echo "Pong 3D embarqué : Info.plist illisible ou absent ($plist)."
        echo "CFBundleIdentifier attendu : $PONG_BUNDLE_ID_ATTENDU"
        echo "Relancer ./reembarquer-pong.sh avant d'intégrer l'app."
        return 1
    fi
    if [ "$obtenu" != "$PONG_BUNDLE_ID_ATTENDU" ]; then
        echo "Pong 3D embarqué : CFBundleIdentifier incorrect ($obtenu)."
        echo "Attendu exactement : $PONG_BUNDLE_ID_ATTENDU"
        echo "Relancer ./reembarquer-pong.sh avant d'intégrer l'app."
        return 1
    fi
    return 0
}

# Option : REEMBARQUER_PONG=1 ./build-complet.sh  → recopie d'abord la dernière WIP Pong 3D (voir reembarquer-pong.sh).
if [ "${REEMBARQUER_PONG:-0}" = "1" ]; then ./reembarquer-pong.sh || exit 1; fi
# Les deux chemins (avec ou sans réembarquement) vérifient l'identifiant avant toute intégration.
if [ -d "$PONG_EMB_APP" ]; then
    verifier_identifiant_pong_embarque || exit 1
fi
# Hors macOS : les tests du cœur restent exécutables ; l'assemblage .app attend Swift/AppKit.
if [ "$(uname -s)" != "Darwin" ]; then
    echo "=== tests du cœur (hôte non-macOS) ==="
    (cd core && make test)
    exit $?
fi
mkdir -p logs
LOG="logs/build-$(date +%Y%m%d-%H%M%S).log"
APP="macos/staging-complet/Bloc Fugère 3D.app"
HAVE_MUSIC=0
HAVE_MUSIC_V4=0
HAVE_PONG=0

dir_has_audio() {
    local d="$1" f
    [ -d "$d" ] || return 1
    f=$(find "$d" -type f \( -iname '*.flac' -o -iname '*.m4a' -o -iname '*.mp3' \) -print -quit 2>/dev/null || true)
    [ -n "$f" ]
}

diagnose_optional_assets() {
    HAVE_MUSIC=0; HAVE_MUSIC_V4=0; HAVE_PONG=0
    dir_has_audio macos/music && HAVE_MUSIC=1
    dir_has_audio macos/music-v4 && HAVE_MUSIC_V4=1
    if [ -d "${PONG_EMB_APP:-macos/pong3d-embarque/Pong 3D.app}" ] && [ -f "${PONG_EMB_APP:-macos/pong3d-embarque/Pong 3D.app}/Contents/MacOS/Pong-3D" ]; then
        HAVE_PONG=1
    fi
    if [ "$HAVE_MUSIC" = 1 ] && [ "$HAVE_MUSIC_V4" = 1 ] && [ "$HAVE_PONG" = 1 ]; then
        return 0
    fi
    echo "=== assets optionnels absents (clone Git léger) ==="
    if [ "$HAVE_MUSIC" = 0 ]; then
        echo "• macos/music manque ou ne contient aucun FLAC/M4A/MP3."
        echo "  Ce dossier est exclu par .gitignore (lot lourd, décision 2026-12-02)."
        echo "  Pour le fournir : copier le lot v3 dans macos/music/ (arborescence <tune>/NN-style-vN.flac, ou NN-*.flac à plat)."
        echo "  Sans ce lot, FileMusic bascule sur la puce procédurale du cœur."
    fi
    if [ "$HAVE_MUSIC_V4" = 0 ]; then
        echo "• macos/music-v4 manque ou ne contient aucun FLAC/M4A/MP3."
        echo "  Ce dossier est exclu par .gitignore. Copier le lot v4 (mêmes noms que v3) dans macos/music-v4/."
        echo "  Sans ce lot, les menus restent sur music v3, sinon sur la puce procédurale."
    fi
    if [ "$HAVE_PONG" = 0 ]; then
        echo "• macos/pong3d-embarque/Pong 3D.app manque (les bundles *.app/ sont exclus par .gitignore)."
        echo "  Pour le fournir : ./reembarquer-pong.sh"
        echo "  Source attendue : ~/Pong3D/macos/wip/Pong 3D WIP.app (binaire Contents/MacOS/Pong-3D)."
        echo "  Sans cette app, le secret 5 clics VOIX reste inactif."
    fi
    if [ "$STRICT" = 1 ]; then
        echo "--strict : assets requis absents, build interrompu."
        return 1
    fi
    echo "Poursuite du build en mode dégradé. Relancer avec --strict pour bloquer."
    return 0
}

copy_optional_music() {
    local dest="$APP/Contents/Resources"
    if [ "$HAVE_MUSIC" = 1 ] && [ "$HAVE_MUSIC_V4" = 1 ]; then
        cp -c -R macos/music macos/music-v4 "$dest/"
        return 0
    fi
    if [ "$HAVE_MUSIC" = 1 ]; then
        cp -c -R macos/music "$dest/"
    else
        mkdir -p "$dest/music"
        echo "mode dégradé : macos/music non copié (puce procédurale)."
    fi
    if [ "$HAVE_MUSIC_V4" = 1 ]; then
        cp -c -R macos/music-v4 "$dest/"
    else
        mkdir -p "$dest/music-v4"
        echo "mode dégradé : macos/music-v4 non copié."
    fi
}

build() {
    set -e
    diagnose_optional_assets
    echo "=== tests du cœur (Bloc Fugère + Gilligan) ==="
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
    echo "=== tests migration UserDefaults Mac (domaine persistant seulement) ==="
    mkdir -p logs/save-migrate-mac-build
    swiftc -swift-version 6 -O -module-name SaveMigrateMacTests $S/SaveMigrateDefaults.swift tests-save-migrate-mac/main.swift -o logs/save-migrate-mac-build/save-migrate-mac-tests
    ./logs/save-migrate-mac-build/save-migrate-mac-tests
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
        mv "$APP" "macos/staging-complet/.precedents/Bloc Fugère 3D-$(date +%Y%m%d-%H%M%S).app"
    fi
    mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/gilligan"
    cp .build/release/BlocFugeur3D "$APP/Contents/MacOS/Bloc-Fugere-3D"
    cp macos/Info.plist "$APP/Contents/Info.plist"
    copy_optional_music
    mkdir -p "$APP/Contents/Resources/voices"; cp -f macos/voices/*.mp3 "$APP/Contents/Resources/voices/" 2>/dev/null || true
    if [ -f macos/voices/manifest_voix_fugere3d.json ]; then
        cp -f macos/voices/manifest_voix_fugere3d.json "$APP/Contents/Resources/voices/"
    fi
    if [ -d assets/audio/sfx ]; then
        mkdir -p "$APP/Contents/Resources/sfx"
        cp -R assets/audio/sfx/. "$APP/Contents/Resources/sfx/"
    fi
    INTRO=""
    if [ -f intro-blocfugere-20s.mp4 ]; then INTRO="intro-blocfugere-20s.mp4"
    elif [ -f macos/intro-blocfugere-20s.mp4 ]; then INTRO="macos/intro-blocfugere-20s.mp4"
    elif [ -f intro-blocfugeur-20s.mp4 ]; then INTRO="intro-blocfugeur-20s.mp4"
    fi
    if [ -n "$INTRO" ]; then
        cp -f "$INTRO" "$APP/Contents/Resources/intro.mp4"
        cp -f "$INTRO" "$APP/Contents/Resources/intro-blocfugere-20s.mp4"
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
    if [ "$HAVE_PONG" = 1 ]; then
        verifier_identifiant_pong_embarque || exit 1
        mkdir -p "$APP/Contents/Resources/Pong3D"
        cp -R "$PONG_EMB_APP" "$APP/Contents/Resources/Pong3D/"
        ./logs/pong-secret-build/pong-secret-tests "$PWD/$APP/Contents/Resources"
    elif [ "${BF_REQUIRE_PONG:-0}" = "1" ]; then
        echo "Pong 3D requis (BF_REQUIRE_PONG=1) mais absent."; exit 1
    else
        echo "mode dégradé : Pong 3D embarqué absent, secret VOIX inactif."
        ./logs/pong-secret-build/pong-secret-tests
    fi
    chmod +x "$APP/Contents/MacOS/Bloc-Fugere-3D"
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
