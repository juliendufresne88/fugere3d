#!/bin/bash
# 07 — l'arbre actuel NE COMPILE PAS tout seul depuis 14 h 37 (macos/Sources/BlocFugeur3D/G3DExtraSounds.swift, ajouté par un
# autre agent : « static var assetsDirectory » refusé par Swift 6). Pour vérifier quand même le patch v3 sur l'arbre ACTUEL :
# copie fraîche → integration.patch → dans la COPIE seulement, « nonisolated(unsafe) » sur cette ligne (fichier hors patch) → build
# release (non lancé). macos/ n'est pas touché. Journal : _logs/07_build_contournement.log
source "$HOME/TetrisGilligan/contrib/camera-gags-3d/v3/_tools/env.sh"
exec > >(tee -a "$V3/_logs/07_build_contournement.log") 2>&1
echo "=== $(date) : début 07_build_contournement (pid $$) ==="
TG="$HOME/TetrisGilligan"
AX="$V3/_tmp/appcheck-contournement-$(date +%H%M%S)"
mkdir -p "$AX/macos"; cp -p "$TG/Package.swift" "$AX/" && cp -Rp "$TG/core" "$AX/" && cp -Rp "$TG/macos/Sources" "$AX/macos/"
patch -p1 -d "$AX" < "$V3/integration.patch" > /dev/null; echo "code patch v3 (copie $AX) : $?"
F="$AX/macos/Sources/BlocFugeur3D/G3DExtraSounds.swift"
if [ -f "$F" ]; then
  sed -i '' 's/^    static var assetsDirectory: URL?/    nonisolated(unsafe) static var assetsDirectory: URL?/' "$F"
  grep -n "assetsDirectory: URL?" "$F"
fi
swift build --package-path "$AX" --scratch-path "$V3/_tmp/appcheck-contournement-build" --cache-path "$V3/_tmp/spm-cache" --config-path "$V3/_tmp/spm-config" --security-path "$V3/_tmp/spm-security" -c release --product BlocFugeur3D 2>&1 | grep -E "error:|Build of product" | sort -u ; echo "code swift build (patch v3 + contournement dans la copie) : ${PIPESTATUS[0]}"
echo "=== $(date) : FIN 07_build_contournement ==="
