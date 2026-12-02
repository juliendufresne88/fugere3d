#!/bin/zsh
# selftest-v3 (lecture seule, build dans logs-gilligan) puis UNE relance de l'app de travail, captures de la plage et FPS.
cd ~/TetrisGilligan || exit 1
STAMP=$(date +%H%M%S)
LOG="$HOME/TetrisGilligan/contrib/feuilles/logs/lancer-$STAMP.log"
exec > >(tee "$LOG") 2>&1
echo "== selftest-v3 (contrib/personnages/v3, build dans logs-gilligan/persov3-build)"
(cd contrib/personnages/v3 && swift run -c release --scratch-path "$HOME/TetrisGilligan/logs-gilligan/persov3-build" selftest-v3 2>&1 | tail -6)
echo "== Lancement unique de « Bloc Fugeur 3D - Gilligan.app » (TG_AUTOTEST=key, TG_STORY_SEEK=21 → plage des naufragés)"
OUT="captures-gilligan/feuilles-integrees"; mkdir -p "$OUT/serie"
pgrep -fl Bloc-Fugeur-3D-Gilligan && echo "(déjà ouverte : pas de relance)" && exit 0
rm -f /tmp/tg-gilligan.log
(TG_AUTOTEST=key TG_STORY_SEEK=21 nohup "./Bloc Fugeur 3D - Gilligan.app/Contents/MacOS/Bloc-Fugeur-3D-Gilligan" > "logs-gilligan/run-feuilles.log" 2>&1 &)
sleep 1; PID=$(pgrep -f "Contents/MacOS/Bloc-Fugeur-3D-Gilligan" | head -1); echo "PID=$PID"
for i in $(seq 1 300); do grep -q "DÉCLENCHEMENT" /tmp/tg-gilligan.log 2>/dev/null && break; sleep 0.05; done
echo "déclenchement : $(grep -c DÉCLENCHEMENT /tmp/tg-gilligan.log 2>/dev/null)"
for k in $(seq 0 23); do sleep 1.5; T=$(printf "%04.1f" $(( 1.5 * (k + 1) ))); screencapture -x "$OUT/serie/t+${T}s.png"; done
echo "== Vivante après ~40 s ?"; ps -p $PID -o pid,etime,%cpu,rss,comm && echo "APP_VIVANTE=oui" || echo "APP_VIVANTE=NON"
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i fugeur | tail -3
echo "== Journal : feuilles + perf"
grep -E "feuilles|perf |histoire: saut|seek" /tmp/tg-gilligan.log | tail -30
cp /tmp/tg-gilligan.log "$OUT/tg-gilligan.log"
echo "LANCER_DONE"
