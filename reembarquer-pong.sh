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

PONG_BUNDLE_ID_ATTENDU="ca.krackhead.pong3d.embedded"
SRC="${PONG_WIP_SRC:-$HOME/Pong3D/macos/wip/Pong 3D WIP.app}"
DIR="${PONG_EMB_DIR:-macos/pong3d-embarque}"
DST="$DIR/Pong 3D.app"
DRY=0; [ "${1:-}" = "--dry-run" ] && DRY=1

chemin_reel() {
    python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

# Motif des enfants d'un dossier. Une racine donne /* et non //*.
motif_enfants() {
    local parent="$1"
    if [ "$parent" = "/" ]; then
        printf '%s\n' '/*'
    else
        printf '%s\n' "$parent"'/*'
    fi
}

chemin_est_sous() {
    local enfant="$1"
    local parent="$2"
    local motif
    [ "$enfant" = "$parent" ] && return 1
    motif=$(motif_enfants "$parent")
    case "$enfant" in
        $motif) return 0 ;;
    esac
    return 1
}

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

recrire_plist_embarque() {
    local plist="$1"
    if [ ! -f "$plist" ]; then
        echo "réécriture impossible : Info.plist introuvable ($plist)" >&2
        return 1
    fi
    if command -v /usr/libexec/PlistBuddy >/dev/null 2>&1; then
        /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ca.krackhead.pong3d.embedded" -c "Set :CFBundleName Pong 3D" -c "Set :CFBundleDisplayName Pong 3D" "$plist"
    elif command -v python3 >/dev/null 2>&1; then
        python3 - "$plist" <<'PY'
import plistlib, sys
path = sys.argv[1]
try:
    with open(path, "rb") as fh:
        data = plistlib.load(fh)
except Exception as exc:
    print(f"réécriture impossible : Info.plist illisible ({exc})", file=sys.stderr)
    sys.exit(1)
data["CFBundleIdentifier"] = "ca.krackhead.pong3d.embedded"
data["CFBundleName"] = "Pong 3D"
data["CFBundleDisplayName"] = "Pong 3D"
try:
    with open(path, "wb") as fh:
        plistlib.dump(data, fh)
except Exception as exc:
    print(f"réécriture impossible : écriture refusée ({exc})", file=sys.stderr)
    sys.exit(1)
PY
    else
        echo "impossible de réécrire Info.plist : PlistBuddy et python3 absents" >&2
        return 1
    fi
}

precedent_unique() {
    local dest n=0
    dest="$DIR/.precedents/Pong 3D-$(date +%Y%m%d-%H%M%S)-$$.app"
    while [ -e "$dest" ]; do
        n=$((n + 1))
        dest="$DIR/.precedents/Pong 3D-$(date +%Y%m%d-%H%M%S)-$$-$n.app"
    done
    printf '%s\n' "$dest"
}

[ -x "$SRC/Contents/MacOS/Pong-3D" ] || { echo "app WIP introuvable : $SRC"; exit 1; }

SRC_REEL=$(chemin_reel "$SRC")
DIR_REEL=$(chemin_reel "$DIR")
if [ "$DIR_REEL" = "/" ]; then
    echo "PONG_EMB_DIR refuse : la cible résolue est la racine du système de fichiers (/)." >&2
    exit 1
fi
if [ "$DIR_REEL" = "$SRC_REEL" ]; then
    echo "PONG_EMB_DIR refuse : la cible résolue pointe sur la source ($SRC_REEL)." >&2
    exit 1
fi
if chemin_est_sous "$DIR_REEL" "$SRC_REEL"; then
    echo "PONG_EMB_DIR refuse : la cible résolue est dans la source ($DIR_REEL)." >&2
    exit 1
fi
if chemin_est_sous "$SRC_REEL" "$DIR_REEL"; then
    echo "PONG_EMB_DIR refuse : la cible résolue contient la source ($DIR_REEL)." >&2
    exit 1
fi

if stat -f %Sm "$SRC/Contents/MacOS/Pong-3D" >/dev/null 2>&1; then
    echo "source : $SRC ($(stat -f %Sm "$SRC/Contents/MacOS/Pong-3D"), $(stat -f %z "$SRC/Contents/MacOS/Pong-3D") octets)"
else
    echo "source : $SRC ($(stat -c %y "$SRC/Contents/MacOS/Pong-3D"), $(stat -c %s "$SRC/Contents/MacOS/Pong-3D") octets)"
fi
if [ "$DRY" = 1 ]; then echo "(simulation : rien n'est modifié)"; exit 0; fi
mkdir -p "$DIR/.precedents"
if [ -e "$DST" ]; then
    PRECEDENT=$(precedent_unique)
    mv "$DST" "$PRECEDENT"
fi
cp -R "$SRC" "$DST"
P="$DST/Contents/Info.plist"
# Identifiant embarqué : ca.krackhead.pong3d.embedded (PlistBuddy sur Mac, python3 ailleurs).
if ! recrire_plist_embarque "$P"; then
    echo "réécriture de CFBundleIdentifier échouée : $P" >&2
    exit 1
fi
if ! OBTENU=$(lire_cfbundleidentifier "$P"); then
    echo "relecture de CFBundleIdentifier échouée : $P" >&2
    exit 1
fi
if [ "$OBTENU" != "$PONG_BUNDLE_ID_ATTENDU" ]; then
    echo "CFBundleIdentifier incorrect après réécriture : $OBTENU" >&2
    echo "Attendu exactement : $PONG_BUNDLE_ID_ATTENDU" >&2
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
