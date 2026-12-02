#!/bin/bash
# 09 : fabrique et vérifie correctif-duree-lentille.patch SANS toucher macos/ (rien n'est lancé) :
#  (1) copies a, b, c (Package.swift + core/ + macos/Sources) dans v3/_tmp/correctif-<heure>/, integration.patch v3 sur les trois ;
#  (2) edit_correctif.py sur b ; diff -ruN a → b = correctif-duree-lentille.patch ;
#  (3) c : dry-run puis application, comparaison avec b ; dry-run lecture seule sur l'arbre réel ; compatibilité avec integration-mesure.patch ;
#  (4) compilation release de c. Journal : _logs/09_correctif_check.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/09_correctif_check.log") 2>&1
echo "=== $(date) : début 09_correctif_check (pid $$) ==="
TG="$HOME/TetrisGilligan"
C="$V3/_tmp/correctif-$(date +%H%M%S)"
P="$V3/correctif-duree-lentille.patch"
for D in a b c; do mkdir -p "$C/$D/macos"; cp -p "$TG/Package.swift" "$C/$D/" && cp -Rp "$TG/core" "$C/$D/" && cp -Rp "$TG/macos/Sources" "$C/$D/macos/"; done
for D in a b c; do patch -s -p1 -d "$C/$D" < "$V3/integration.patch"; echo "code integration.patch v3 sur la copie $D : $?"; done
python3 "$V3/_tools/edit_correctif.py" "$C/b"; echo "code edit_correctif : $?"
( cd "$C" && diff -ruN a/macos/Sources b/macos/Sources ) > "$P"; echo "code diff (1 attendu) : $?"
wc -l "$P"; md5 -q "$P"; grep '^+++ \|^--- ' "$P"
patch --dry-run -p1 -d "$C/c" < "$P"; echo "code dry-run correctif sur c (arbre actuel + v3) : $?"
patch -p1 -d "$C/c" < "$P"; echo "code application correctif sur c : $?"
diff -r "$C/b/macos/Sources" "$C/c/macos/Sources" > /dev/null && echo "IDENTIQUES : c = b" || echo "DIFFÉRENTS : c ≠ b"
patch --dry-run -p1 -d "$TG" < "$P" > /dev/null 2>&1; echo "code dry-run correctif sur l'arbre RÉEL sans v3 (lecture seule) : $?"
patch --dry-run -p1 -d "$C/c" < "$V3/mesure-en-jeu/integration-mesure.patch" > /dev/null; echo "code dry-run integration-mesure.patch sur c (après correctif) : $?"
grep -n "LensWindow" "$C/c/macos/Sources/BlocFugeur3D/Globe/GilliganStory.swift"
echo "--- compilation release de la copie c (non lancée) ---"
swift build --package-path "$C/c" --scratch-path "$V3/_tmp/correctif-build" --cache-path "$V3/_tmp/spm-cache" --config-path "$V3/_tmp/spm-config" --security-path "$V3/_tmp/spm-security" -c release --product BlocFugeur3D 2>&1 | grep -E " error: |LensWindow|Build of product" | sort -u ; echo "code swift build copie c : ${PIPESTATUS[0]}"
echo "=== $(date) : FIN 09_correctif_check ==="
