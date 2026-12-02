#!/bin/zsh
# Intègre les feuilles tropicales dans la copie de travail puis recompile (build-gilligan.sh). Ne lance PAS l'app.
cd ~/TetrisGilligan || exit 1
STAMP=$(date +%H%M%S)
BK="logs-gilligan/backup-avant-feuilles-$STAMP"
LOG="$HOME/TetrisGilligan/contrib/feuilles/logs/integrer-$STAMP.log"
exec > >(tee "$LOG") 2>&1
echo "== Intégration feuilles — $(date '+%Y-%m-%d %H:%M:%S %Z')"
echo "== 1. Sauvegarde horodatée : $BK"
mkdir -p "$BK" && cp -c -R macos "$BK/macos" && cp build-gilligan.sh "$BK/build-gilligan.sh" || { echo "SAUVEGARDE ÉCHOUÉE — arrêt"; exit 1; }
du -sh "$BK"; ls "$BK"
echo "== 2. Copie du module dans macos/Sources/BlocFugeur3D/Feuilles/"
mkdir -p macos/Sources/BlocFugeur3D/Feuilles
cp -v contrib/feuilles/Sources/FeuillesGilligan/*.swift macos/Sources/BlocFugeur3D/Feuilles/
echo "== 3. Patch de GlobeRenderer.swift et build-gilligan.sh"
python3 contrib/feuilles/integration/patch_integration.py || { echo "PATCH ÉCHOUÉ — arrêt (sauvegarde intacte dans $BK)"; exit 1; }
diff -u "$BK/macos/Sources/BlocFugeur3D/Globe/GlobeRenderer.swift" macos/Sources/BlocFugeur3D/Globe/GlobeRenderer.swift > contrib/feuilles/integration/GlobeRenderer.diff
diff -u "$BK/build-gilligan.sh" build-gilligan.sh > contrib/feuilles/integration/build-gilligan.diff
wc -l contrib/feuilles/integration/*.diff
echo "== 4. Recompilation : ./build-gilligan.sh"
./build-gilligan.sh
RC=$?
echo "== Tests (extrait du journal de build)"
grep -E "Test run with|RÉSULTAT|BILAN|OK \(|échec|ÉCHEC|passed|failed|2956|selftest|textures OK|Application prête" logs-gilligan/last-build.log | head -60
echo "INTEGRATION_BUILD_EXIT=$RC"
