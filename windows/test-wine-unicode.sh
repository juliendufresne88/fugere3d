#!/bin/bash
# Test Wine : profil et dossier d'exe accentués (« Hélène Łukasz »).
# Prérequis : pack Windows déjà produit, MinGW, Wine.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
MINGW_CC="${MINGW_CC:-x86_64-w64-mingw32-gcc}"
STAGE="$ROOT/dist/Bloc-Fugere-3D-win64"
if [ ! -f "$STAGE/BlocFugere3D.exe" ] && [ -f "$ROOT/windows/build/bin/BlocFugere3D.exe" ]; then
    STAGE="$ROOT/windows/build/bin"
fi
ACC="Hélène Łukasz"
WORKDIR="${TMPDIR:-/tmp}/bf-wine-unicode-$$"
PREFIX="$WORKDIR/wine"
FAIL=0

need() {
    command -v "$1" >/dev/null 2>&1 || { echo "outil manquant : $1"; exit 1; }
}

need "$MINGW_CC"
need wine

if [ ! -f "$STAGE/BlocFugere3D.exe" ] || [ ! -f "$STAGE/blocfugeur.dll" ]; then
    echo "pack Windows absent : lancer ./windows/pack-windows.sh"
    exit 1
fi

cleanup() {
    status=$?
    wineserver -k >/dev/null 2>&1 || true
    wineserver -w >/dev/null 2>&1 || true
    i=0
    while [ "$i" -lt 8 ]; do
        rm -rf "$WORKDIR" 2>/dev/null && break
        i=$((i + 1))
        sleep 0.5
    done
    # Wine 10 peut encore tenir le préfixe : le résultat des tests prime.
    rm -rf "$WORKDIR" >/dev/null 2>&1 || true
    exit "$status"
}
trap cleanup EXIT

mkdir -p "$PREFIX"
export WINEPREFIX="$PREFIX"
export WINEDEBUG="${WINEDEBUG:--all}"
export WINEDLLOVERRIDES="mscoree,mshtml="
wineboot -u >/dev/null

PROFILE_UNIX="$PREFIX/drive_c/users/$ACC"
GAME_UNIX="$WORKDIR/$ACC/Bloc Fugère 3D"
TEMP_UNIX="$PROFILE_UNIX/Temp"
mkdir -p "$PROFILE_UNIX/AppData/Roaming/BlocFugeur3D" \
         "$PROFILE_UNIX/AppData/Local" \
         "$TEMP_UNIX" \
         "$GAME_UNIX/fonts" \
         "$GAME_UNIX/assets/audio/sfx/blocs" \
         "$GAME_UNIX/sounds"

printf 'best 11\n' > "$PROFILE_UNIX/AppData/Roaming/BlocFugeur3D/scores.txt"
cp -a "$STAGE/." "$GAME_UNIX/"

# GetTempPathW lit HKCU\Environment. On y place le profil accentué.
wine reg add "HKCU\\Environment" /v TEMP /t REG_SZ /d "C:\\users\\${ACC}\\Temp" /f >/dev/null
wine reg add "HKCU\\Environment" /v TMP /t REG_SZ /d "C:\\users\\${ACC}\\Temp" /f >/dev/null
wine reg add "HKCU\\Environment" /v APPDATA /t REG_SZ /d "C:\\users\\${ACC}\\AppData\\Roaming" /f >/dev/null

echo "=== compilation des tests MinGW ==="
mkdir -p "$ROOT/core/build"
"$MINGW_CC" -std=c11 -Wall -Wextra -Werror -O1 -g -Icore/include \
    -o "$ROOT/core/build/test_save_migrate.exe" \
    core/tests/test_save_migrate.c core/src/*.c -lm -pthread
"$MINGW_CC" -std=c11 -Wall -Wextra -Werror -O1 -g -Icore/include \
    -o "$ROOT/core/build/test_fs_utf8.exe" \
    core/tests/test_fs_utf8.c core/src/*.c -lm -pthread
"$MINGW_CC" -std=c11 -Wall -Wextra -Werror -O1 -g -Icore/include -Iwindows/src \
    -o "$GAME_UNIX/test_assets_unicode.exe" \
    windows/tests/test_assets_unicode.c windows/src/paths_win.c windows/src/wav_pcm.c \
    core/src/bf_fs_utf8.c -lm -lwinmm
"$MINGW_CC" -std=c11 -Wall -Wextra -Werror -O1 -g -Icore/include -Iwindows/src \
    -o "$GAME_UNIX/test_playsound_path.exe" \
    windows/tests/test_playsound_path.c windows/src/paths_win.c \
    core/src/bf_fs_utf8.c -lwinmm
"$MINGW_CC" -std=c11 -Wall -Wextra -Werror -O1 -g -Icore/include -Iwindows/src \
    -o "$GAME_UNIX/test_save_path.exe" \
    windows/tests/test_save_path.c windows/src/save_path_win.c \
    core/src/bf_fs_utf8.c

echo "=== test_fs_utf8.exe sous Wine, profil ${ACC} ==="
if ! wine "$ROOT/core/build/test_fs_utf8.exe"; then
    echo "ÉCHEC test_fs_utf8.exe"
    FAIL=1
fi

echo "=== test_save_migrate.exe sous Wine, profil ${ACC} ==="
if ! wine "$ROOT/core/build/test_save_migrate.exe"; then
    echo "ÉCHEC test_save_migrate.exe"
    FAIL=1
fi

echo "=== assets à côté de l'exe dans « ${ACC} » ==="
if ! (cd "$GAME_UNIX" && wine ./test_assets_unicode.exe); then
    echo "ÉCHEC test_assets_unicode.exe"
    FAIL=1
fi

echo "=== garde PlaySoundW, bornes 255 / 256 / 257, dossier « ${ACC} » ==="
if ! (cd "$GAME_UNIX" && wine ./test_playsound_path.exe); then
    echo "ÉCHEC test_playsound_path.exe"
    FAIL=1
fi

echo "=== chemin de sauvegarde > 1023 octets, dossier « ${ACC} » ==="
if ! (cd "$GAME_UNIX" && wine ./test_save_path.exe); then
    echo "ÉCHEC test_save_path.exe"
    FAIL=1
fi

if [ "$FAIL" -ne 0 ]; then
    echo "tests Wine Unicode : ÉCHEC"
    exit 1
fi
echo "OK tests Wine Unicode (${ACC})"
