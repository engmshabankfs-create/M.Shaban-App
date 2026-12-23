; M.Shaban staff build - Windows installer (Inno Setup 6)
; Built on the GitHub Actions windows runner; the exe carries staff.ico.

#define AppName "M.Shaban"
#define AppVersion GetEnv("STAFF_VERSION")
#if AppVersion == ""
  #define AppVersion "1.1.1"
#endif

[Setup]
AppId={{6C4A2E31-9B77-4D2A-8F1C-5E7B3A9D4C10}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=M.Shaban
AppPublisherURL=https://engmshabankfs-create.github.io/M.Shaban/
DefaultDirName={localappdata}\M.Shaban Staff
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir=..\..\out
OutputBaseFilename=M.Shaban-Setup-{#AppVersion}
SetupIconFile=staff.ico
UninstallDisplayIcon={app}\staff.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=no
MinVersion=10.0

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[Files]
Source: "..\dist\M.Shaban\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "staff.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\M.Shaban.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\staff.ico"; Flags: runminimized
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\M.Shaban.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\staff.ico"; Flags: runminimized; Tasks: desktopicon

[Run]
Filename: "{app}\M.Shaban.cmd"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent runminimized

[UninstallDelete]
Type: filesandordirs; Name: "{app}\data"
