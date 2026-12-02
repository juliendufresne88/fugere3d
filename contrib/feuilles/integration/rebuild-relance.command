#!/bin/zsh
# Autorisé par Julien à 12 h 38 : fermer l'app de travail, recompiler, relancer UNE fois.
cd ~/TetrisGilligan || exit 1
LOG="$HOME/TetrisGilligan/contrib/feuilles/logs/rebuild-relance-$(date +%H%M%S).log"
exec > >(tee "$LOG") 2>&1
echo "== 1. Fermeture propre de l'app (PID 60961)"
osascript -e 'tell application id "ca.blocfugeur.jeu.gilligan" to quit'
for i in $(seq 1 40); do ps -p 60961 >/dev/null || break; sleep 0.25; done
ps -p 60961 >/dev/null && { echo "PID 60961 TOUJOURS LÀ — arrêt, pas de build"; exit 1; } || echo "PID 60961 parti"
echo "== 2. ./build-gilligan.sh"
./build-gilligan.sh; RC=$?
grep -E "checks ok|RÉSULTAT|Test run with|BILAN BANC|textures OK" logs-gilligan/last-build.log
echo "BUILD_EXIT=$RC"
[[ $RC -ne 0 ]] && { echo "build en échec : pas de relance"; echo "RELANCE_DONE"; exit 1; }
echo "== 3. Relance unique (TG_AUTOTEST=key, TG_STORY_SEEK=21)"
rm -f /tmp/tg-gilligan.log
(TG_AUTOTEST=key TG_STORY_SEEK=21 nohup "./Bloc Fugeur 3D - Gilligan.app/Contents/MacOS/Bloc-Fugeur-3D-Gilligan" > "logs-gilligan/run-feuilles-2.log" 2>&1 &)
sleep 1; PID=$(pgrep -f "Contents/MacOS/Bloc-Fugeur-3D-Gilligan" | head -1); echo "PID=$PID"
echo "APP_LANCEE"
sleep 32; ps -p $PID -o pid,etime,%cpu,rss && echo "APP_VIVANTE_30S=oui" || echo "APP_VIVANTE_30S=NON"
sleep 20
grep -E "feuilles|perf " /tmp/tg-gilligan.log
echo "RELANCE_DONE"
