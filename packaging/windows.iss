; Inno Setup 6. Build: ISCC /DAppVersion=1.6.0 packaging\windows.iss
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{5E0C7F0B-6B0E-4C55-9E0D-2F6A3F1B7C41}
AppName=Мышцемер
AppVersion={#AppVersion}
AppPublisher=mikethefirst0
DefaultDirName={autopf}\Myshcemer
DisableProgramGroupPage=yes
DisableDirPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\opora.exe
OutputDir=..\dist
OutputBaseFilename=Myshcemer-Windows
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Мышцемер"; Filename: "{app}\opora.exe"
Name: "{autodesktop}\Мышцемер"; Filename: "{app}\opora.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\opora.exe"; Description: "{cm:LaunchProgram,Мышцемер}"; Flags: nowait postinstall skipifsilent
