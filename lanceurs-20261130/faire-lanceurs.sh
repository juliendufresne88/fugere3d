#!/bin/bash
# Assemble les 3 lanceurs (dans apps/) puis les copie dans /Applications. Aucune suppression hors de leurs propres bundles.
set -e
cd "$(dirname "$0")"
make_app() { # nom id mode icns
  local A="apps/$1.app"
  mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
  cp -f Lanceur "$A/Contents/MacOS/Lanceur"
  cp -f "icns/$4" "$A/Contents/Resources/AppIcon.icns"
  cat > "$A/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$1</string>
<key>CFBundleDisplayName</key><string>$1</string>
<key>CFBundleIdentifier</key><string>$2</string>
<key>CFBundleExecutable</key><string>Lanceur</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleDevelopmentRegion</key><string>fr-CA</string>
<key>BFLanceurMode</key><string>$3</string>
</dict></plist>
PL
  codesign --force -s - "$A" >/dev/null 2>&1 || true
  mkdir -p "/Applications/$1.app"
  ditto "$A" "/Applications/$1.app"
  touch "/Applications/$1.app"
}
make_app "Bloc Fugère 3D" ca.blocfugeur.lanceur jeu AppIcon-blocfugeur.icns
make_app "Tetris Gilligan" ca.blocfugeur.lanceur.gilligan gilligan AppIcon-gilligan.icns
make_app "Tetris Gilligan" ca.blocfugeur.lanceur.guiliam gilligan AppIcon-gilligan.icns
make_app "Pong 3D" ca.blocfugeur.lanceur.pong pong AppIcon-pong.icns
