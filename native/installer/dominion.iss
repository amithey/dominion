; DOMINION Windows installer (Inno Setup 6). Built by native/build-windows.ps1,
; which exports the game to dist/DOMINION.exe first and passes the version:
;   ISCC /DAppVersion=0.9.0 native\installer\dominion.iss
; With /DLauncherOnly it makes DOMINION-Launcher-Setup.exe: a small installer with the
; launcher alone, which downloads the game. Both install the same program (one AppId,
; one folder), and the shortcuts open the launcher, which keeps the game up to date.
; Installs per user by default (no administrator prompt); the first page lets
; the player choose an install for all users instead.

#ifndef AppVersion
  #define AppVersion "0.9.0"
#endif
#ifndef AppLabel
  #define AppLabel ""
#endif
#define AppName "DOMINION"
#define AppExe "DOMINION.exe"
#define LauncherExe "DOMINION-Launcher.exe"
#define Root "..\.."

[Setup]
AppId={{6F1C2A7E-4B3D-4E8A-9C21-D0A1B2C3E4F5}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion} {#AppLabel}
AppPublisher=Amit Heymans
AppPublisherURL=https://github.com/amithey/dominion
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
; The launcher writes to the game's folder, so by itself it is installed for one user.
#ifndef LauncherOnly
PrivilegesRequiredOverridesAllowed=dialog
#endif
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#Root}\dist
#ifdef LauncherOnly
OutputBaseFilename=DOMINION-Launcher-Setup
#else
OutputBaseFilename=DOMINION-Setup
#endif
SetupIconFile=dominion.ico
UninstallDisplayIcon={app}\{#LauncherExe}
UninstallDisplayName={#AppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName={#AppName} {#AppLabel}
VersionInfoDescription={#AppName} Setup

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "ALPHA-README.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Root}\dist\{#LauncherExe}"; DestDir: "{app}"; Flags: ignoreversion
#ifndef LauncherOnly
Source: "{#Root}\dist\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
#endif
Source: "{#Root}\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Root}\native\godot\ui\fonts\*-OFL.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#LauncherExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#LauncherExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\ALPHA-README.txt"; Description: "Read the alpha notes (what to expect, how to report a problem)"; Flags: shellexec postinstall skipifsilent unchecked
Filename: "{app}\{#LauncherExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

; What the launcher put there after the installer.
[UninstallDelete]
Type: files; Name: "{app}\{#AppExe}"
Type: files; Name: "{app}\installed.json"
Type: files; Name: "{app}\{#LauncherExe}.old"
Type: files; Name: "{app}\{#LauncherExe}.new"
Type: filesandordirs; Name: "{app}\.update"
Type: filesandordirs; Name: "{localappdata}\DOMINION Launcher"

; Saved games and settings live in %APPDATA%\DOMINION and are kept on
; uninstall, so reinstalling or upgrading keeps the player's progress.
