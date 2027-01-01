#!/bin/bash
# Vérifie que reembarquer-pong.sh réécrit CFBundleIdentifier en ca.krackhead.pong3d.embedded,
# que build-complet.sh refuse un identifiant incorrect, et les garde-fous de chemins / sauvegarde.
# Construit une fausse Pong3D.app minimale, lance les scripts sur des dossiers temporaires,
# puis lit le plist (plutil si présent, sinon python3 plistlib).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/reembarquer-pong.sh"
BUILD="$ROOT/build-complet.sh"
ATTENDU="ca.krackhead.pong3d.embedded"
SOURCE_ID="ca.krackhead.pong3d"

ok=0
fail=0
check() {
    if eval "$2"; then
        echo "  OK     $1"
        ok=$((ok + 1))
    else
        echo "  ÉCHEC  $1"
        fail=$((fail + 1))
    fi
}

lire_bundle_id() {
    local plist="$1"
    if command -v plutil >/dev/null 2>&1; then
        plutil -extract CFBundleIdentifier raw "$plist"
    else
        python3 - "$plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as fh:
    data = plistlib.load(fh)
print(data.get("CFBundleIdentifier", ""))
PY
    fi
}

ecrire_app_factice() {
    local app="$1" bundle_id="$2"
    mkdir -p "$app/Contents/MacOS"
    printf '#!/bin/sh\nexit 0\n' > "$app/Contents/MacOS/Pong-3D"
    chmod +x "$app/Contents/MacOS/Pong-3D"
    python3 - "$app/Contents/Info.plist" "$bundle_id" <<'PY'
import plistlib, sys
path, bundle_id = sys.argv[1], sys.argv[2]
data = {
    "CFBundleIdentifier": bundle_id,
    "CFBundleName": "Pong 3D WIP",
    "CFBundleDisplayName": "Pong 3D WIP",
    "CFBundleExecutable": "Pong-3D",
    "CFBundlePackageType": "APPL",
}
with open(path, "wb") as fh:
    plistlib.dump(data, fh)
PY
}

echo "=== réembarquement Pong : identifiant embarqué ==="
bash -n "$SCRIPT"
bash -n "$BUILD"
bash -n "$0"
check "syntaxe bash des scripts touchés" "true"
check "le script écrit $ATTENDU" "grep -q '$ATTENDU' '$SCRIPT'"
check "le script n'écrit plus com.crackheads.pong3d.embedded" "! grep -q 'Set :CFBundleIdentifier com.crackheads.pong3d.embedded' '$SCRIPT'"
check "build-complet vérifie $ATTENDU" "grep -q '$ATTENDU' '$BUILD'"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

SRC="$TMP/Pong3D.app"
EMB="$TMP/embarque"
ecrire_app_factice "$SRC" "$SOURCE_ID"
mkdir -p "$EMB"

check "fausse app source : identifiant $SOURCE_ID" "[ \"\$(lire_bundle_id '$SRC/Contents/Info.plist')\" = '$SOURCE_ID' ]"

(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$EMB" ./reembarquer-pong.sh
)

PLIST="$EMB/Pong 3D.app/Contents/Info.plist"
check "copie embarquée présente" "[ -f '$PLIST' ]"
OBTENU="$(lire_bundle_id "$PLIST")"
check "CFBundleIdentifier réécrit en $ATTENDU (obtenu : $OBTENU)" "[ '$OBTENU' = '$ATTENDU' ]"
check "l'identifiant source n'est plus celui de la copie" "[ '$OBTENU' != '$SOURCE_ID' ]"

# Chemin avec espaces.
SRC_ESP="$TMP/Pong 3D WIP.app"
EMB_ESP="$TMP/dossier embarque"
ecrire_app_factice "$SRC_ESP" "$SOURCE_ID"
mkdir -p "$EMB_ESP"
(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC_ESP" PONG_EMB_DIR="$EMB_ESP" ./reembarquer-pong.sh
)
PLIST_ESP="$EMB_ESP/Pong 3D.app/Contents/Info.plist"
if [ -f "$PLIST_ESP" ] && [ "$(lire_bundle_id "$PLIST_ESP")" = "$ATTENDU" ]; then
    echo "  OK     chemin avec espaces : identifiant $ATTENDU"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  chemin avec espaces : identifiant $ATTENDU"
    fail=$((fail + 1))
fi

# Deux lancements dans la même seconde : deux sauvegardes distinctes, rien d'écrasé.
(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$EMB" ./reembarquer-pong.sh
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$EMB" ./reembarquer-pong.sh
)
NB_PREC=$(find "$EMB/.precedents" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')
if [ "$NB_PREC" -ge 2 ]; then
    echo "  OK     sauvegardes uniques dans la même seconde ($NB_PREC dossiers)"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  sauvegardes uniques dans la même seconde ($NB_PREC dossiers)"
    fail=$((fail + 1))
fi

# PONG_EMB_DIR qui pointe sur la source, après résolution réelle.
set +e
out_src=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$SRC" ./reembarquer-pong.sh 2>&1
)
rc_src=$?
set -e
if [ "$rc_src" -ne 0 ] && printf '%s' "$out_src" | grep -q 'PONG_EMB_DIR refuse'; then
    echo "  OK     PONG_EMB_DIR égal à la source : refus"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  PONG_EMB_DIR égal à la source : refus (code $rc_src)"
    fail=$((fail + 1))
fi

set +e
out_in=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$SRC/Contents" ./reembarquer-pong.sh 2>&1
)
rc_in=$?
set -e
if [ "$rc_in" -ne 0 ] && printf '%s' "$out_in" | grep -q 'PONG_EMB_DIR refuse'; then
    echo "  OK     PONG_EMB_DIR dans la source : refus"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  PONG_EMB_DIR dans la source : refus (code $rc_in)"
    fail=$((fail + 1))
fi

PARENT_SRC="$TMP/contient-source"
mkdir -p "$PARENT_SRC"
ecrire_app_factice "$PARENT_SRC/Pong 3D WIP.app" "$SOURCE_ID"
set +e
out_cont=$(
    cd "$ROOT"
    PONG_WIP_SRC="$PARENT_SRC/Pong 3D WIP.app" PONG_EMB_DIR="$PARENT_SRC" ./reembarquer-pong.sh 2>&1
)
rc_cont=$?
set -e
if [ "$rc_cont" -ne 0 ] && printf '%s' "$out_cont" | grep -q 'PONG_EMB_DIR refuse'; then
    echo "  OK     PONG_EMB_DIR contient la source : refus"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  PONG_EMB_DIR contient la source : refus (code $rc_cont)"
    fail=$((fail + 1))
fi

# Plist illisible : réécriture impossible, exit non zéro.
SRC_BAD="$TMP/Pong illisible.app"
EMB_BAD="$TMP/embarque-illisible"
ecrire_app_factice "$SRC_BAD" "$SOURCE_ID"
printf 'ceci n est pas un plist\n' > "$SRC_BAD/Contents/Info.plist"
mkdir -p "$EMB_BAD"
set +e
out_bad=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC_BAD" PONG_EMB_DIR="$EMB_BAD" ./reembarquer-pong.sh 2>&1
)
rc_bad=$?
set -e
if [ "$rc_bad" -ne 0 ]; then
    echo "  OK     plist illisible : reembarquer-pong.sh exit non zéro"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  plist illisible : reembarquer-pong.sh exit non zéro"
    fail=$((fail + 1))
fi

# Copie déjà présente avec le mauvais identifiant : build-complet refuse, sans REEMBARQUER_PONG.
EMB_MAUVAIS="$TMP/embarque-mauvais-id"
ecrire_app_factice "$EMB_MAUVAIS/Pong 3D.app" "$SOURCE_ID"
set +e
out_build=$(
    cd "$ROOT"
    PONG_EMB_DIR="$EMB_MAUVAIS" ./build-complet.sh 2>&1
)
rc_build=$?
set -e
if [ "$rc_build" -ne 0 ] && printf '%s' "$out_build" | grep -q 'CFBundleIdentifier incorrect'; then
    echo "  OK     build-complet refuse un identifiant incorrect"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  build-complet refuse un identifiant incorrect (code $rc_build)"
    printf '%s\n' "$out_build"
    fail=$((fail + 1))
fi

racine_intact() {
    [ ! -e "/Pong 3D.app" ] && [ ! -L "/Pong 3D.app" ] && [ ! -e "/.precedents" ] && [ ! -L "/.precedents" ]
}

refuser_racine() {
    local label="$1"
    local dir="$2"
    local out rc
    if ! racine_intact; then
        echo "  ÉCHEC  $label : la racine était déjà touchée avant le test"
        fail=$((fail + 1))
        return
    fi
    set +e
    out=$(
        cd "$ROOT"
        PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$dir" ./reembarquer-pong.sh 2>&1
    )
    rc=$?
    set -e
    if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'racine du système de fichiers' && racine_intact; then
        echo "  OK     $label"
        ok=$((ok + 1))
    else
        echo "  ÉCHEC  $label (code $rc)"
        printf '%s\n' "$out"
        fail=$((fail + 1))
    fi
}

refuser_racine "PONG_EMB_DIR=/ : refus, racine intacte" "/"
refuser_racine "PONG_EMB_DIR=/./ : refus, racine intacte" "/./"
# Sur Linux, /tmp/.. se résout en /. Sur macOS, /tmp est un lien vers /private/tmp,
# donc /tmp/.. devient /private ; /tmp/../.. se résout alors en /.
CHEMIN_POINTPOINT="/tmp/.."
if [ "$(python3 -c 'import os; print(os.path.realpath("/tmp/.."))')" != "/" ]; then
    CHEMIN_POINTPOINT="/tmp/../.."
fi
refuser_racine "PONG_EMB_DIR=$CHEMIN_POINTPOINT (résolu en /) : refus, racine intacte" "$CHEMIN_POINTPOINT"

LIEN_RACINE="$TMP/lien-vers-racine"
ln -s / "$LIEN_RACINE"
refuser_racine "PONG_EMB_DIR lien symbolique vers / : refus, racine intacte" "$LIEN_RACINE"

set +e
out_build_racine=$(
    cd "$ROOT"
    PONG_EMB_DIR="/" ./build-complet.sh 2>&1
)
rc_build_racine=$?
set -e
if [ "$rc_build_racine" -ne 0 ] && printf '%s' "$out_build_racine" | grep -q 'racine du système de fichiers' && ! printf '%s' "$out_build_racine" | grep -q 'tests du cœur' && racine_intact; then
    echo "  OK     build-complet refuse PONG_EMB_DIR=/ avant toute exécution"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  build-complet refuse PONG_EMB_DIR=/ avant toute exécution (code $rc_build_racine)"
    printf '%s\n' "$out_build_racine"
    fail=$((fail + 1))
fi

# Nom de dossier avec caractères de motif : la comparaison doit rester littérale.
GLOB_PARENT="$TMP/a[b]*?"
GLOB_LEURRE="$TMP/abXYZ"
mkdir -p "$GLOB_PARENT" "$GLOB_LEURRE"
ecrire_app_factice "$GLOB_LEURRE/Pong 3D WIP.app" "$SOURCE_ID"
set +e
out_glob=$(
    cd "$ROOT"
    PONG_WIP_SRC="$GLOB_LEURRE/Pong 3D WIP.app" PONG_EMB_DIR="$GLOB_PARENT" ./reembarquer-pong.sh 2>&1
)
rc_glob=$?
set -e
if [ "$rc_glob" -eq 0 ] && [ -f "$GLOB_PARENT/Pong 3D.app/Contents/Info.plist" ]; then
    echo "  OK     dossier a[b]*? : comparaison littérale, pas un motif"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  dossier a[b]*? : comparaison littérale, pas un motif (code $rc_glob)"
    printf '%s\n' "$out_glob"
    fail=$((fail + 1))
fi

# Absence de python3 : la vérification de racine ne doit pas être sautée.
FAKEBIN="$TMP/sans-python"
mkdir -p "$FAKEBIN"
printf '#!/bin/sh\nexit 127\n' > "$FAKEBIN/python3"
chmod +x "$FAKEBIN/python3"
set +e
out_nopy=$(
    cd "$ROOT"
    PATH="$FAKEBIN:$PATH" PONG_EMB_DIR="/" ./build-complet.sh 2>&1
)
rc_nopy=$?
set -e
if [ "$rc_nopy" -ne 0 ] && printf '%s' "$out_nopy" | grep -q 'PONG_EMB_DIR refuse' && ! printf '%s' "$out_nopy" | grep -q 'tests du cœur' && racine_intact; then
    echo "  OK     sans python3 : build-complet refuse encore la racine"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  sans python3 : build-complet refuse encore la racine (code $rc_nopy)"
    printf '%s\n' "$out_nopy"
    fail=$((fail + 1))
fi

printf '#!/bin/sh\nexit 127\n' > "$FAKEBIN/realpath"
chmod +x "$FAKEBIN/realpath"
set +e
out_nores=$(
    cd "$ROOT"
    PATH="$FAKEBIN:$PATH" PONG_EMB_DIR="/" ./build-complet.sh 2>&1
)
rc_nores=$?
set -e
if [ "$rc_nores" -ne 0 ] && printf '%s' "$out_nores" | grep -q 'PONG_EMB_DIR refuse' && ! printf '%s' "$out_nores" | grep -q 'tests du cœur' && racine_intact; then
    echo "  OK     sans python3 ni realpath : résolution refusée, rien n'est sauté"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  sans python3 ni realpath : résolution refusée, rien n'est sauté (code $rc_nores)"
    printf '%s\n' "$out_nores"
    fail=$((fail + 1))
fi

# PATH restreint : python3 et realpath réellement absents, pas seulement en échec.
PATH_RESTREINT="$TMP/path-restreint"
mkdir -p "$PATH_RESTREINT"
for outil in bash dirname uname stat mkdir cp mv chmod cat grep readlink ln rm; do
    if command -v "$outil" >/dev/null 2>&1; then
        ln -s "$(command -v "$outil")" "$PATH_RESTREINT/$outil"
    fi
done

refuser_racine_build() {
    local label="$1"
    local dir="$2"
    local out rc
    set +e
    out=$(
        cd "$ROOT"
        PATH="$PATH_RESTREINT" PONG_EMB_DIR="$dir" ./build-complet.sh 2>&1
    )
    rc=$?
    set -e
    if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'racine du système de fichiers' && ! printf '%s' "$out" | grep -q 'tests du cœur' && racine_intact; then
        echo "  OK     $label"
        ok=$((ok + 1))
    else
        echo "  ÉCHEC  $label (code $rc)"
        printf '%s\n' "$out"
        fail=$((fail + 1))
    fi
}

refuser_racine_build "repli cd -P seul : // reconnu comme /" "//"
refuser_racine_build "repli cd -P seul : /// reconnu comme /" "///"

MANQUANT="$TMP/dossier-pas-encore-cree"
set +e
out_manquant=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$MANQUANT" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_manquant=$?
set -e
if [ "$rc_manquant" -eq 0 ] && ! printf '%s' "$out_manquant" | grep -q 'PONG_EMB_DIR refuse'; then
    echo "  OK     sans python3 : dossier inexistant valide accepté"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  sans python3 : dossier inexistant valide accepté (code $rc_manquant)"
    printf '%s\n' "$out_manquant"
    fail=$((fail + 1))
fi

set +e
out_sous=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$SRC/pas-encore" ./build-complet.sh 2>&1
)
rc_sous=$?
set -e
if [ "$rc_sous" -ne 0 ] && printf '%s' "$out_sous" | grep -q 'PONG_EMB_DIR refuse' && ! printf '%s' "$out_sous" | grep -q 'tests du cœur'; then
    echo "  OK     sans python3 : dossier inexistant sous la source refusé"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  sans python3 : dossier inexistant sous la source refusé (code $rc_sous)"
    printf '%s\n' "$out_sous"
    fail=$((fail + 1))
fi

refuser_racine_build "sans python3 : /chemin-inexistant/.. résolu en /" "/chemin-inexistant-reembarquer/.."

CIBLE_TIRET="$ROOT/-embarque-repli-test"
rm -rf -- "$CIBLE_TIRET"
mkdir -p -- "$CIBLE_TIRET"
set +e
out_tiret=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="-embarque-repli-test" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_tiret=$?
set -e
rm -rf -- "$CIBLE_TIRET"
if [ "$rc_tiret" -eq 0 ] && ! printf '%s' "$out_tiret" | grep -q 'refuse'; then
    echo "  OK     chemin commençant par - accepté grâce à --"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  chemin commençant par - accepté grâce à -- (code $rc_tiret)"
    printf '%s\n' "$out_tiret"
    fail=$((fail + 1))
fi

# Copie présente avec plist illisible : build-complet refuse.
EMB_ILLISIBLE="$TMP/embarque-plist-illisible"
ecrire_app_factice "$EMB_ILLISIBLE/Pong 3D.app" "$ATTENDU"
printf 'plist cassé\n' > "$EMB_ILLISIBLE/Pong 3D.app/Contents/Info.plist"
set +e
out_build_bad=$(
    cd "$ROOT"
    PONG_EMB_DIR="$EMB_ILLISIBLE" ./build-complet.sh 2>&1
)
rc_build_bad=$?
set -e
if [ "$rc_build_bad" -ne 0 ] && printf '%s' "$out_build_bad" | grep -q 'Info.plist illisible'; then
    echo "  OK     build-complet refuse un plist illisible"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  build-complet refuse un plist illisible (code $rc_build_bad)"
    printf '%s\n' "$out_build_bad"
    fail=$((fail + 1))
fi

echo
if [ "$fail" -eq 0 ]; then
    echo "OK $ok vérifications réembarquement Pong"
    exit 0
fi
echo "ÉCHECS : $fail (sur $((ok + fail)) vérifications)"
exit 1
