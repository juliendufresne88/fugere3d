; Installeur Inno Setup pour Bloc-Fugeur 3D (Windows 64 bits).
; Prérequis : compiler d'abord windows/pack-windows.sh (dossier dist/Bloc-Fugeur-3D-win64).
; Puis : "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" windows\installer\BlocFugeur3D.iss

#define MyAppName "Bloc-Fugeur 3D"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Krackhead Productions"
#define MyAppExeName "BlocFugeur3D.exe"

[Setup]
AppId={{8F3C2A91-6B47-4E1D-9C20-BF3D11A7E601}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\Bloc-Fugeur 3D
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=..\..\dist
OutputBaseFilename=Bloc-Fugeur-3D-win64-setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\{#MyAppExeName}
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Créer un raccourci sur le Bureau"; GroupDescription: "Raccourcis :"; Flags: unchecked

[Files]
Source: "..\..\dist\Bloc-Fugeur-3D-win64\BlocFugeur3D.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\blocfugeur.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\LISEZMOI.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\fonts\*"; DestDir: "{app}\fonts"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\LiberationSans-Regular.ttf"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\LiberationSans-Bold.ttf"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\LICENSE-Liberation.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\Bloc-Fugeur-3D-win64\voices\*"; DestDir: "{app}\voices"; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist
Source: "..\..\dist\Bloc-Fugeur-3D-win64\assets\audio\sfx\*"; DestDir: "{app}\assets\audio\sfx"; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist
Source: "..\..\dist\Bloc-Fugeur-3D-win64\music\*"; DestDir: "{app}\music"; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist
Source: "..\..\dist\Bloc-Fugeur-3D-win64\music-v4\*"; DestDir: "{app}\music-v4"; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Désinstaller {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Lancer {#MyAppName}"; Flags: nowait postinstall skipifsilent
