# Lanceurs /Applications (30 nov. 2026)
- /Applications/Bloc Fugère 3D.app  (ca.blocfugeur.lanceur)          → ouvre staging-complet/Bloc Fugère 3D.app
- /Applications/Tetris Gilligan.app (ca.blocfugeur.lanceur.gilligan) → ouvre le jeu complet avec TG_START=guiliam (entrée directe + intro) ; si le jeu est déjà ouvert : notification `ca.blocfugeur.jeu.mode` = gilligan (bascule dans Tetris Gilligan, pas seulement le premier plan)
- /Applications/Tetris Gilligan.app (ca.blocfugeur.lanceur.guiliam) → même lancement que Tetris Gilligan.app (mode interne `gilligan`, TG_START=guiliam, intro jouée) ; l’ancien lanceur est conservé
- /Applications/Pong 3D.app         (ca.blocfugeur.lanceur.pong)     → ouvre …/Resources/Pong3D/Pong 3D.app ; si Bloc Fugère est déjà ouvert, il coupe d'abord sa musique (`mode` = pong)
Journal : ~/Library/Logs/BlocFugeur-lanceurs.log
Refaire : swiftc -O -target arm64-apple-macos13.0 -o Lanceur Lanceur.swift && python3 icones.py png && (iconset → icns) && ./faire-lanceurs.sh

## Proposition NON appliquée pour build-complet.sh (icône dans le jeu lui-même)
Après la ligne `cp macos/Info.plist "$APP/Contents/Info.plist"` :
    cp -f lanceurs-20261130/icns/AppIcon-blocfugeur.icns "$APP/Contents/Resources/AppIcon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true
