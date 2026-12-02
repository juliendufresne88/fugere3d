#!/bin/bash
# 06 — fabrique et vérifie les patchs v3 SANS toucher macos/ :
#   (0) make_patch_v3.py : lit l'arbre actuel (lecture seule), écrit integration.patch (substitution du patch v2)
#       et integration-sur-v2.patch (par-dessus le patch v2) ;
#   (1) patch --dry-run des deux sur l'arbre réel (aucune écriture ; le 2e sur une copie déjà patchée v2) ;
#   (2) copie de Package.swift + core/ + macos/Sources dans v3/_tmp/appcheck-*, application sur la COPIE, build release
#       de l'app copiée (swift build, rien n'est lancé). Journal : _logs/06_patch_check.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/06_patch_check.log") 2>&1
echo "=== $(date) : début 06_patch_check (pid $$) ==="
TG="$HOME/TetrisGilligan"
python3 "$V3/_tools/make_patch_v3.py"; echo "code make_patch : $?"
echo "--- (1a) dry-run integration.patch sur l'arbre réel (aucune écriture) ---"
patch --dry-run -p1 -d "$TG" < "$V3/integration.patch"; echo "code dry-run substitution : $?"
echo "--- (1c) dry-run integration-build-gilligan.patch sur l'arbre réel ---"
patch --dry-run -p1 -d "$TG" < "$V3/integration-build-gilligan.patch"; echo "code dry-run build-gilligan : $?"
echo "--- (1b) dry-run du patch v2 sur l'arbre réel (rappel) ---"
patch --dry-run -p1 -d "$TG" < "$TG/contrib/camera-gags-3d/v2/integration.patch" > /dev/null; echo "code dry-run v2 : $?"
AC="$V3/_tmp/appcheck-$(date +%H%M%S)"
AV="$V3/_tmp/appcheck-surv2-$(date +%H%M%S)"
AB="$V3/_tmp/appcheck-temoin-$(date +%H%M%S)"   # témoin non patché, copié au même moment
for D in "$AC" "$AV" "$AB"; do mkdir -p "$D/macos"; cp -p "$TG/Package.swift" "$D/" && cp -Rp "$TG/core" "$D/" && cp -Rp "$TG/macos/Sources" "$D/macos/"; done
echo "--- (2a) substitution : integration.patch sur la copie $AC ---"
patch -p1 -d "$AC" < "$V3/integration.patch"; echo "code patch : $?"
echo "--- (2b) par-dessus v2 : patch v2 puis integration-sur-v2.patch sur la copie $AV ---"
patch -p1 -d "$AV" < "$TG/contrib/camera-gags-3d/v2/integration.patch" > /dev/null; echo "code patch v2 : $?"
patch --dry-run -p1 -d "$AV" < "$V3/integration-sur-v2.patch" > /dev/null; echo "code dry-run sur-v2 : $?"
patch -p1 -d "$AV" < "$V3/integration-sur-v2.patch"; echo "code patch sur-v2 : $?"
echo "--- les deux chemins donnent-ils le même arbre ? ---"
diff -r "$AC/macos/Sources" "$AV/macos/Sources" > /dev/null && echo "IDENTIQUES (substitution = v2 + sur-v2)" || echo "DIFFÉRENTS"
for f in G3DCore G3DLensModel G3DMeshes G3DOffscreen G3DRenderer G3DScene G3DShaders G3DSounds; do
  cmp -s "$AC/macos/Sources/BlocFugeur3D/CameraGags3D/$f.swift" "$V3/Sources/CameraGags3DGilligan/$f.swift" && echo "identique à v3 : $f" || echo "DIFFÉRENT de v3 : $f"
done
echo "--- compilation release de l'app copiée (non lancée) ---"
swift build --package-path "$AC" --scratch-path "$V3/_tmp/appcheck-build" --cache-path "$V3/_tmp/spm-cache" --config-path "$V3/_tmp/spm-config" --security-path "$V3/_tmp/spm-security" -c release --product BlocFugeur3D 2>&1 | grep -E "error:|Build of product|Compiling BlocFugeur3D" | sort -u ; echo "code swift build app copiée : ${PIPESTATUS[0]}"
echo "--- (3) témoin : compilation release de l'arbre actuel NON patché (copie $AB, non lancée) ---"
swift build --package-path "$AB" --scratch-path "$V3/_tmp/appcheck-temoin-build" --cache-path "$V3/_tmp/spm-cache" --config-path "$V3/_tmp/spm-config" --security-path "$V3/_tmp/spm-security" -c release --product BlocFugeur3D 2>&1 | grep -E "error:|Build of product|Compiling BlocFugeur3D" | sort -u ; echo "code swift build témoin non patché : ${PIPESTATUS[0]}"
echo "=== $(date) : FIN 06_patch_check ==="
