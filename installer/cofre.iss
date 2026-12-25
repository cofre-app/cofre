; Installer for Cofre. Build it with tools\build_installer.ps1, which passes
; AppVersion and puts the files to install in build\installer\files.
#ifndef AppVersion
  #error Run tools\build_installer.ps1 instead of compiling this directly.
#endif

[Setup]
; Never change AppId: it is how a new version finds and replaces the old one.
; (The test build from tools\e2e gets its own, to stay apart from a real one.)
#ifdef TestBuild
AppId=CofreE2E
AppName=Cofre test
#else
AppId={{7C0B7A52-5F0E-4B0B-9C3B-2E1D6A4F8C11}
AppName=Cofre
#endif
AppVersion={#AppVersion}
AppVerName=Cofre {#AppVersion}
AppPublisher=Cofre
; For the current Windows user only, so no administrator password is needed.
PrivilegesRequired=lowest
DefaultDirName={autopf}\Cofre
DisableProgramGroupPage=yes
DisableDirPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
LicenseFile=..\LICENSE
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\Cofre.exe
OutputDir=..\build\installer
#ifdef TestBuild
OutputBaseFilename=Cofre-Test-Setup
#else
OutputBaseFilename=Cofre-Setup-{#AppVersion}
#endif
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; Asks for Cofre to be closed first (windows/runner/main.cpp makes the mutex),
; rather than ending it, so a running save is never cut off.
AppMutex=CofrePasswordManager
CloseApplications=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; Leftovers of the previous version.
Type: filesandordirs; Name: "{app}\data"
Type: filesandordirs; Name: "{app}\extension"
Type: files; Name: "{app}\*.dll"

[Files]
Source: "..\build\installer\files\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
; Where Chrome and Edge find the connector for the browser extension.
Root: HKCU; Subkey: "Software\Google\Chrome\NativeMessagingHosts\dev.cofre.bridge"; ValueType: string; ValueData: "{app}\dev.cofre.bridge.json"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Microsoft\Edge\NativeMessagingHosts\dev.cofre.bridge"; ValueType: string; ValueData: "{app}\dev.cofre.bridge.json"; Flags: uninsdeletekey

[Icons]
#ifdef TestBuild
#define Shortcut "Cofre test"
#else
#define Shortcut "Cofre"
#endif
Name: "{autoprograms}\{#Shortcut}"; Filename: "{app}\Cofre.exe"
Name: "{autodesktop}\{#Shortcut}"; Filename: "{app}\Cofre.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Cofre.exe"; Description: "{cm:LaunchProgram,Cofre}"; Flags: nowait postinstall skipifsilent

; Uninstalling leaves vaults, settings and backups alone on purpose.
