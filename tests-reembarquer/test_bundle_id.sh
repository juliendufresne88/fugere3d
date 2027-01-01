#!/bin/bash
# Vérifie que reembarquer-pong.sh réécrit CFBundleIdentifier en ca.krackhead.pong3d.embedded,
# que build-complet.sh refuse un identifiant incorrect, et les garde-fous de chemins / sauvegarde.
# Construit une fausse Pong3D.app minimale, lance les scripts sur des dossiers temporaires,
# puis lit le plist (plutil si présent, sinon lecture XML, sans exiger python3).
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
    elif [ -x /usr/libexec/PlistBuddy ]; then
        /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$plist"
    else
        awk '/<key>CFBundleIdentifier<\/key>/ { getline; gsub(/.*<string>|<\/string>.*/, ""); print; exit }' "$plist"
    fi
}

ecrire_app_factice() {
    local app="$1" bundle_id="$2"
    mkdir -p "$app/Contents/MacOS"
    printf '#!/bin/sh\nexit 0\n' > "$app/Contents/MacOS/Pong-3D"
    chmod +x "$app/Contents/MacOS/Pong-3D"
    cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>${bundle_id}</string>
	<key>CFBundleName</key>
	<string>Pong 3D WIP</string>
	<key>CFBundleDisplayName</key>
	<string>Pong 3D WIP</string>
	<key>CFBundleExecutable</key>
	<string>Pong-3D</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
</dict>
</plist>
EOF
}

echo "=== réembarquement Pong : identifiant embarqué ==="
bash -n "$SCRIPT"
bash -n "$BUILD"
bash -n "$ROOT/scripts/chemins.sh"
bash -n "$0"
check "syntaxe bash des scripts touchés" "true"
check "le script écrit $ATTENDU" "grep -q '$ATTENDU' '$SCRIPT'"
check "le script n'écrit plus com.crackheads.pong3d.embedded" "! grep -q 'Set :CFBundleIdentifier com.crackheads.pong3d.embedded' '$SCRIPT'"
check "build-complet vérifie $ATTENDU" "grep -q '$ATTENDU' '$BUILD'"

TMP=$(mktemp -d)
trap 'if [ -f "$TMP/chemins.sh.sauve" ] && [ ! -f "$ROOT/scripts/chemins.sh" ]; then cp "$TMP/chemins.sh.sauve" "$ROOT/scripts/chemins.sh"; fi; rm -rf "$TMP"' EXIT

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
POINTPOINT_RESOLU="/tmp/.."
if [ -d /tmp/.. ]; then
    POINTPOINT_RESOLU=$(cd -P -- /tmp/.. && pwd -P)
fi
if [ "$POINTPOINT_RESOLU" != "/" ]; then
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
for outil in bash dirname uname stat mkdir cp mv chmod cat grep readlink ln rm mktemp sed tail; do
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

# realpath sans python3 : le chemin en - doit passer par realpath, et -- doit être transmis.
REALPATH_REEL=$(command -v realpath || true)
PATH_REALPATH="$TMP/path-realpath"
mkdir -p "$PATH_REALPATH"
for outil in bash dirname uname stat mkdir cp mv chmod cat grep readlink ln rm mktemp sed tail; do
    if command -v "$outil" >/dev/null 2>&1; then
        ln -s "$(command -v "$outil")" "$PATH_REALPATH/$outil"
    fi
done
REALPATH_LOG="$TMP/realpath.log"
: > "$REALPATH_LOG"
if [ -n "$REALPATH_REEL" ]; then
    cat > "$PATH_REALPATH/realpath" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$REALPATH_LOG"
if [ "\${1:-}" != "--" ]; then
    echo "realpath: -- manquant" >&2
    exit 2
fi
exec "$REALPATH_REEL" "\$@"
EOF
    chmod +x "$PATH_REALPATH/realpath"
fi

TIRET_TMP=$(mktemp -d "$TMP/tiret.XXXXXX")
mkdir -- "$TIRET_TMP/-embarque"
set +e
out_tiret=$(
    cd "$ROOT"
    PATH="$PATH_REALPATH" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$TIRET_TMP/-embarque" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_tiret=$?
set -e
if [ -n "$REALPATH_REEL" ] && [ "$rc_tiret" -eq 0 ] && ! printf '%s' "$out_tiret" | grep -q 'refuse' && grep -F -- "-- $TIRET_TMP/-embarque" "$REALPATH_LOG" >/dev/null; then
    echo "  OK     chemin dont un élément commence par - : realpath reçoit --"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  chemin dont un élément commence par - : realpath reçoit -- (code $rc_tiret)"
    printf '%s\n' "$out_tiret"
    printf 'journal realpath :\n'
    cat "$REALPATH_LOG" || true
    fail=$((fail + 1))
fi

# Lien suivi de .. : le lien est résolu avant la remontée.
LIEN_VERS_RACINE="$TMP/lien-vers-slash"
ln -s / "$LIEN_VERS_RACINE"
set +e
out_lien_racine=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$LIEN_VERS_RACINE/.." ./reembarquer-pong.sh --dry-run 2>&1
)
rc_lien_racine=$?
set -e
if [ "$rc_lien_racine" -ne 0 ] && printf '%s' "$out_lien_racine" | grep -q 'racine du système de fichiers' && racine_intact; then
    echo "  OK     lien vers / suivi de .. : refusé"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  lien vers / suivi de .. : refusé (code $rc_lien_racine)"
    printf '%s\n' "$out_lien_racine"
    fail=$((fail + 1))
fi

PARENT_LIEN="$TMP/parent-lien"
mkdir -p "$PARENT_LIEN/sous"
ln -s "$PARENT_LIEN" "$PARENT_LIEN/sous/lien-parent"
set +e
out_lien_parent=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$PARENT_LIEN/sous/lien-parent/.." ./reembarquer-pong.sh --dry-run 2>&1
)
rc_lien_parent=$?
set -e
# lien-parent -> PARENT_LIEN, puis .. remonte à TMP, qui contient la source.
if [ "$rc_lien_parent" -ne 0 ] && printf '%s' "$out_lien_parent" | grep -q 'PONG_EMB_DIR refuse'; then
    echo "  OK     lien vers un parent suivi de .. : refusé car il vise un parent de la source"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  lien vers un parent suivi de .. : refusé car il vise un parent de la source (code $rc_lien_parent)"
    printf '%s\n' "$out_lien_parent"
    fail=$((fail + 1))
fi

AUTRE_PARENT=$(mktemp -d /var/tmp/reembarquer-lien.XXXXXX)
mkdir -p "$AUTRE_PARENT/sous"
ln -s "$AUTRE_PARENT" "$AUTRE_PARENT/sous/lien-ailleurs"
set +e
out_lien_ailleurs=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$AUTRE_PARENT/sous/lien-ailleurs/.." ./reembarquer-pong.sh --dry-run 2>&1
)
rc_lien_ailleurs=$?
set -e
rm -rf -- "$AUTRE_PARENT"
if [ "$rc_lien_ailleurs" -eq 0 ] && ! printf '%s' "$out_lien_ailleurs" | grep -q 'refuse'; then
    echo "  OK     lien vers un parent suivi de .. : résolu avant la remontée"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  lien vers un parent suivi de .. : résolu avant la remontée (code $rc_lien_ailleurs)"
    printf '%s\n' "$out_lien_ailleurs"
    fail=$((fail + 1))
fi

# Boucle de liens : la limite globale doit faire échouer la résolution.
BOUCLE_A="$TMP/boucle-a"
BOUCLE_B="$TMP/boucle-b"
ln -s "$BOUCLE_B" "$BOUCLE_A"
ln -s "$BOUCLE_A" "$BOUCLE_B"
set +e
out_boucle=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$BOUCLE_A" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_boucle=$?
set -e
if [ "$rc_boucle" -ne 0 ] && printf '%s' "$out_boucle" | grep -q 'boucle de liens'; then
    echo "  OK     boucle de liens : résolution refusée"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  boucle de liens : résolution refusée (code $rc_boucle)"
    printf '%s\n' "$out_boucle"
    fail=$((fail + 1))
fi

# Source irrésoluble : build-complet refuse au lieu de sauter le contrôle.
set +e
out_src_boucle=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$BOUCLE_A" PONG_EMB_DIR="$TMP/embarque-src-boucle" ./build-complet.sh 2>&1
)
rc_src_boucle=$?
set -e
if [ "$rc_src_boucle" -ne 0 ] && printf '%s' "$out_src_boucle" | grep -q 'boucle de liens' && ! printf '%s' "$out_src_boucle" | grep -q 'tests du cœur'; then
    echo "  OK     build-complet refuse une source irrésoluble"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  build-complet refuse une source irrésoluble (code $rc_src_boucle)"
    printf '%s\n' "$out_src_boucle"
    fail=$((fail + 1))
fi

# Lien, même cassé, sur Pong 3D.app ou .precedents : refus avant écriture.
EMB_LIEN="$TMP/embarque-lien-casse"
mkdir -p "$EMB_LIEN"
ln -s "$TMP/cible-absente" "$EMB_LIEN/Pong 3D.app"
set +e
out_lien_casse=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$EMB_LIEN" ./reembarquer-pong.sh 2>&1
)
rc_lien_casse=$?
set -e
if [ "$rc_lien_casse" -ne 0 ] && printf '%s' "$out_lien_casse" | grep -q 'lien symbolique' && [ ! -e "$TMP/cible-absente" ]; then
    echo "  OK     lien cassé Pong 3D.app : refus avant cp -R"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  lien cassé Pong 3D.app : refus avant cp -R (code $rc_lien_casse)"
    printf '%s\n' "$out_lien_casse"
    fail=$((fail + 1))
fi

EMB_PREC="$TMP/embarque-precedents-lien"
mkdir -p "$EMB_PREC"
ln -s "$TMP/precedents-ailleurs" "$EMB_PREC/.precedents"
set +e
out_prec=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$EMB_PREC" ./reembarquer-pong.sh 2>&1
)
rc_prec=$?
set -e
if [ "$rc_prec" -ne 0 ] && printf '%s' "$out_prec" | grep -q 'lien symbolique' && [ ! -e "$TMP/precedents-ailleurs" ]; then
    echo "  OK     lien cassé .precedents : refus avant écriture"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  lien cassé .precedents : refus avant écriture (code $rc_prec)"
    printf '%s\n' "$out_prec"
    fail=$((fail + 1))
fi

# Boucle hors du chemin résolu : elle ne doit pas bloquer.
SRC_BOUCLE_INTERNE="$TMP/source-boucle-interne.app"
ecrire_app_factice "$SRC_BOUCLE_INTERNE" "$SOURCE_ID"
mkdir -p "$SRC_BOUCLE_INTERNE/Contents/Extra"
ln -s "$SRC_BOUCLE_INTERNE/Contents/Extra/b" "$SRC_BOUCLE_INTERNE/Contents/Extra/a"
ln -s "$SRC_BOUCLE_INTERNE/Contents/Extra/a" "$SRC_BOUCLE_INTERNE/Contents/Extra/b"
set +e
out_interne=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC_BOUCLE_INTERNE" PONG_EMB_DIR="$TMP/embarque-boucle-interne" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_interne=$?
set -e
if [ "$rc_interne" -eq 0 ] && ! printf '%s' "$out_interne" | grep -q 'boucle de liens'; then
    echo "  OK     boucle hors du chemin source : le dry-run passe"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  boucle hors du chemin source : le dry-run passe (code $rc_interne)"
    printf '%s\n' "$out_interne"
    fail=$((fail + 1))
fi

# Lien relatif suivi de .. : discriminant contre une normalisation purement lexicale.
# Physique : ailleurs/lien -> projet/interieur, donc lien/.. = projet, qui contient la source.
# Lexical : ailleurs/lien/.. = ailleurs, qui ne recoupe pas la source et serait accepté.
PROJET_REL="$TMP/projet-rel"
AILLEURS_REL="$TMP/ailleurs-rel"
mkdir -p "$PROJET_REL/interieur" "$AILLEURS_REL"
SRC_REL="$PROJET_REL/Pong3D.app"
ecrire_app_factice "$SRC_REL" "$SOURCE_ID"
ln -s "../projet-rel/interieur" "$AILLEURS_REL/lien"
set +e
out_rel=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC_REL" PONG_EMB_DIR="$AILLEURS_REL/lien/.." ./reembarquer-pong.sh --dry-run 2>&1
)
rc_rel=$?
out_rel_py=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC_REL" PONG_EMB_DIR="$AILLEURS_REL/lien/.." ./reembarquer-pong.sh --dry-run 2>&1
)
rc_rel_py=$?
set -e
if [ "$rc_rel" -ne 0 ] && printf '%s' "$out_rel" | grep -q 'contient la source' && [ "$rc_rel_py" -ne 0 ] && printf '%s' "$out_rel_py" | grep -q 'contient la source'; then
    echo "  OK     lien relatif suivi de .. : la cible contient la source"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  lien relatif suivi de .. : la cible contient la source (repli $rc_rel, python $rc_rel_py)"
    printf '%s\n' "$out_rel"
    printf '%s\n' "$out_rel_py"
    fail=$((fail + 1))
fi

# Chemin relatif commençant par - : realpath, pas le repli, et -- transmis.
NOM_TIRET="-repli-relatif-$$"
mkdir -- "$ROOT/$NOM_TIRET"
: > "$REALPATH_LOG"
set +e
out_rel_tiret=$(
    cd "$ROOT"
    PATH="$PATH_REALPATH" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$NOM_TIRET" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_rel_tiret=$?
rm -rf -- "$ROOT/$NOM_TIRET"
set -e
if [ -n "$REALPATH_REEL" ] && [ "$rc_rel_tiret" -eq 0 ] && ! printf '%s' "$out_rel_tiret" | grep -q 'refuse' && grep -F -- "-- $NOM_TIRET" "$REALPATH_LOG" >/dev/null; then
    echo "  OK     chemin relatif commençant par - : realpath reçoit --"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  chemin relatif commençant par - : realpath reçoit -- (code $rc_rel_tiret)"
    printf '%s\n' "$out_rel_tiret"
    printf 'journal realpath :\n'
    cat "$REALPATH_LOG" || true
    fail=$((fail + 1))
fi

# Boucle de liens en voie python3 : strict=True doit refuser.
set +e
out_boucle_py=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$BOUCLE_A" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_boucle_py=$?
set -e
if [ "$rc_boucle_py" -ne 0 ] && printf '%s' "$out_boucle_py" | grep -q 'boucle de liens'; then
    echo "  OK     python3 strict=True : boucle de liens refusée"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  python3 strict=True : boucle de liens refusée (code $rc_boucle_py)"
    printf '%s\n' "$out_boucle_py"
    fail=$((fail + 1))
fi

# Absence de chemins.sh : code 1 et message sur stderr.
CHEMINS_SAUVE="$TMP/chemins.sh.sauve"
cp "$ROOT/scripts/chemins.sh" "$CHEMINS_SAUVE"
rm -f "$ROOT/scripts/chemins.sh"
set +e
out_sans_stdout=$(
    cd "$ROOT"
    PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$TMP/embarque-sans-chemins" ./reembarquer-pong.sh --dry-run 2>"$TMP/sans-chemins.err"
)
rc_sans=$?
out_sans_err=$(cat "$TMP/sans-chemins.err")
out_build_stdout=$(
    cd "$ROOT"
    PONG_EMB_DIR="$TMP/embarque-sans-chemins" ./build-complet.sh 2>"$TMP/sans-chemins-build.err"
)
rc_sans_build=$?
out_build_err=$(cat "$TMP/sans-chemins-build.err")
set -e
cp "$CHEMINS_SAUVE" "$ROOT/scripts/chemins.sh"
if [ "$rc_sans" -eq 1 ] && printf '%s' "$out_sans_err" | grep -q 'fichier de chemins introuvable' && ! printf '%s' "$out_sans_stdout" | grep -q 'fichier de chemins introuvable' && [ "$rc_sans_build" -eq 1 ] && printf '%s' "$out_build_err" | grep -q 'fichier de chemins introuvable' && ! printf '%s' "$out_build_stdout" | grep -q 'fichier de chemins introuvable'; then
    echo "  OK     chemins.sh absent : code 1 et message sur stderr"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  chemins.sh absent : code 1 et message sur stderr (reembarquer $rc_sans, build $rc_sans_build)"
    printf 'stdout reembarquer : %s\nstderr reembarquer : %s\n' "$out_sans_stdout" "$out_sans_err"
    printf 'stdout build : %s\nstderr build : %s\n' "$out_build_stdout" "$out_build_err"
    fail=$((fail + 1))
fi

# Python sans strict : le repli doit encore refuser une boucle, sans realpath.
PYTHON_REEL=$(command -v python3)
PATH_SANS_STRICT="$TMP/path-sans-strict"
mkdir -p "$PATH_SANS_STRICT"
for outil in bash dirname uname stat mkdir cp mv chmod cat grep readlink ln rm mktemp sed tail; do
    if command -v "$outil" >/dev/null 2>&1; then
        ln -s "$(command -v "$outil")" "$PATH_SANS_STRICT/$outil"
    fi
done
cat > "$PATH_SANS_STRICT/python3" <<EOF
#!$PYTHON_REEL
import os, sys
_reel = os.path.realpath
def _realpath(path, *args, **kwargs):
    if args or "strict" in kwargs:
        raise TypeError("realpath() sans strict")
    return _reel(path)
os.path.realpath = _realpath
if len(sys.argv) >= 3 and sys.argv[1] == "-c":
    code = sys.argv[2]
    sys.argv = ["-c"] + sys.argv[3:]
    exec(compile(code, "<chemins>", "exec"))
else:
    os.execv("$PYTHON_REEL", ["python3"] + sys.argv[1:])
EOF
chmod +x "$PATH_SANS_STRICT/python3"
set +e
out_sans_strict=$(
    cd "$ROOT"
    PATH="$PATH_SANS_STRICT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$BOUCLE_A" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_sans_strict=$?
out_sans_strict_ok=$(
    cd "$ROOT"
    PATH="$PATH_SANS_STRICT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$TMP/embarque-sans-strict" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_sans_strict_ok=$?
set -e
if [ "$rc_sans_strict" -ne 0 ] && printf '%s' "$out_sans_strict" | grep -q 'boucle de liens' && [ "$rc_sans_strict_ok" -eq 0 ] && ! printf '%s' "$out_sans_strict_ok" | grep -q 'refuse'; then
    echo "  OK     python sans strict : boucle refusée, chemin valide accepté"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  python sans strict : boucle refusée, chemin valide accepté (boucle $rc_sans_strict, valide $rc_sans_strict_ok)"
    printf '%s\n' "$out_sans_strict"
    printf '%s\n' "$out_sans_strict_ok"
    fail=$((fail + 1))
fi

# --dry-run laisse le dossier absent.
ABSENT_DRY="$TMP/absent-apres-dry-run"
set +e
out_dry=$(
    cd "$ROOT"
    PATH="$PATH_RESTREINT" PONG_WIP_SRC="$SRC" PONG_EMB_DIR="$ABSENT_DRY" ./reembarquer-pong.sh --dry-run 2>&1
)
rc_dry=$?
set -e
if [ "$rc_dry" -eq 0 ] && [ ! -e "$ABSENT_DRY" ] && [ ! -L "$ABSENT_DRY" ]; then
    echo "  OK     --dry-run laisse le dossier absent"
    ok=$((ok + 1))
else
    echo "  ÉCHEC  --dry-run laisse le dossier absent (code $rc_dry)"
    printf '%s\n' "$out_dry"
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
