#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{69A1D9D9-2513-4E60-93EE-2CEBB193B2CD}
AppName=IBRIX
AppVersion={#AppVersion}
AppPublisher=IBRIX
DefaultDirName={autopf}\IBRIX
DefaultGroupName=IBRIX
OutputDir=..\build\installer
OutputBaseFilename=ibrix-setup-v{#AppVersion}
Compression=lzma
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\my_app.exe

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\IBRIX"; Filename: "{app}\my_app.exe"
Name: "{autodesktop}\IBRIX"; Filename: "{app}\my_app.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"
