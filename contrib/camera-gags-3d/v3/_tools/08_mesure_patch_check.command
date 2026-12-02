#!/bin/bash
# 08 : fabrique et vérifie mesure-en-jeu/integration-mesure.patch (instrumentation OPTIONNELLE, par image) SANS toucher macos/.
#   (1) copie de Package.swift + core/ + macos/Sources dans v3/_tmp/mesurecheck-<heure>/a et /b, puis integration.patch v3 sur les 2 copies ;
#   (2) edit_mesure.py sur la copie b seulement, puis diff a → b = integration-mesure.patch ;
#   (3) copie fraîche c : integration.patch puis integration-mesure.patch (dry-run, puis application), et comparaison avec b ;
#   (4) compilation release de la copie c (rien n'est lancé). Journal : _logs/08_mesure_patch_check.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/08_mesure_patch_check.log") 2>&1
echo "=== $(date) : début 08_mesure_patch_check (pid $$) ==="
TG="$HOME/TetrisGilligan"
M="$V3/_tmp/mesurecheck-$(date +%H%M%S)"
for D in a b c; do mkdir -p "$M/$D/macos"; cp -p "$TG/Package.swift" "$M/$D/" && cp -Rp "$TG/core" "$M/$D/" && cp -Rp "$TG/macos/Sources" "$M/$D/macos/"; done
for D in a b c; do patch -s -p1 -d "$M/$D" < "$V3/integration.patch"; echo "code integration.patch v3 sur la copie $D : $?"; done
python3 "$V3/_tools/edit_mesure.py" "$M/b/macos/Sources/BlocFugeur3D/Globe/GlobeScene.swift"; echo "code edit_mesure : $?"
F=macos/Sources/BlocFugeur3D/Globe/GlobeScene.swift
( cd "$M" && diff -u "a/$F" "b/$F" ) > "$V3/mesure-en-jeu/integration-mesure.patch"; echo "code diff (1 = différences, attendu) : $?"
wc -l "$V3/mesure-en-jeu/integration-mesure.patch"; md5 -q "$V3/mesure-en-jeu/integration-mesure.patch"
grep -c '^+' "$V3/mesure-en-jeu/integration-mesure.patch" | sed 's/^/lignes ajoutées (avec en-tête +++) : /'
patch --dry-run -p1 -d "$M/c" < "$V3/mesure-en-jeu/integration-mesure.patch"; echo "code dry-run mesure sur c (v3 déjà appliqué) : $?"
patch -p1 -d "$M/c" < "$V3/mesure-en-jeu/integration-mesure.patch"; echo "code patch mesure sur c : $?"
diff -r "$M/b/macos/Sources" "$M/c/macos/Sources" > /dev/null && echo "IDENTIQUES : c (v3 + integration-mesure.patch) = b" || echo "DIFFÉRENTS : c ≠ b"
patch --dry-run -p1 -d "$TG" < "$V3/mesure-en-jeu/integration-mesure.patch" > /dev/null 2>&1; echo "code dry-run mesure sur l'arbre RÉEL non patché v3 (≠ 0 attendu : il faut v3 d'abord) : $?"
echo "--- compilation release de la copie c (non lancée) ---"
swift build --package-path "$M/c" --scratch-path "$V3/_tmp/mesurecheck-build" --cache-path "$V3/_tmp/spm-cache" --config-path "$V3/_tmp/spm-config" --security-path "$V3/_tmp/spm-security" -c release --product BlocFugeur3D 2>&1 | grep -E "error:|warning: .*GlobeScene|Build of product" | sort -u ; echo "code swift build copie c : ${PIPESTATUS[0]}"
echo "=== $(date) : FIN 08_mesure_patch_check ==="
