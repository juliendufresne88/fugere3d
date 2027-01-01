# Lanceurs /Applications (30 nov. 2026, noms techniques mis à jour)
- /Applications/Bloc Fugère 3D.app  (ca.krackhead.blocfugere3d.lanceur)          → ouvre staging-complet/Bloc Fugère 3D.app
- /Applications/Tetris Gilligan.app (ca.krackhead.blocfugere3d.lanceur.gilligan) → ouvre le jeu complet avec TG_START=gilligan (entrée directe + intro) ; si le jeu est déjà ouvert : notification `ca.krackhead.blocfugere3d.mode` = gilligan (bascule dans Tetris Gilligan, pas seulement le premier plan)
- /Applications/Pong 3D.app         (ca.krackhead.blocfugere3d.lanceur.pong)     → ouvre …/Resources/Pong3D/Pong 3D.app ; si Bloc Fugère est déjà ouvert, il coupe d'abord sa musique (`mode` = pong)
Journal : ~/Library/Logs/BlocFugere-lanceurs.log
Refaire : swiftc -O -target arm64-apple-macos13.0 -o Lanceur Lanceur.swift && python3 icones.py png && (iconset → icns) && ./faire-lanceurs.sh

## Proposition NON appliquée pour build-complet.sh (icône dans le jeu lui-même)
Après la ligne `cp macos/Info.plist "$APP/Contents/Info.plist"` :
    cp -f lanceurs-20261130/icns/AppIcon-blocfugere.icns "$APP/Contents/Resources/AppIcon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true

## Migration des sauvegardes Mac
Au lancement, `~/Library/Application Support/Bloc-Fugere3D` reçoit une copie des anciens dossiers
(`Bloc-Fugeur3D-complet`, `Bloc-Fugeur3D`, `BlocFugeur3D`, `Bloc-Fugeur3D-Gilligan`, `BlocFugere3D`) si le fichier
nouveau manque. Rien n'est écrasé, rien n'est supprimé.
Les clés UserDefaults de l'ancien domaine `ca.blocfugeur.jeu` (et de l'ancien staging
`ca.blocfugeur.jeu.staging` s'il existe) sont recopiées vers le domaine
`ca.krackhead.blocfugere3d` sous les clés `blocfugere.*`. Seul le domaine persistant de l'ancienne
app est lu (`persistentDomain`), jamais NSGlobalDomain. Un domaine absent n'est pas une erreur.
Un domaine illisible ou un échec d'écriture ne pose pas le drapeau, pour retenter au lancement suivant.
L'ancien domaine n'est pas supprimé.
