; M.Shaban Master - Windows installer (Inno Setup 6)
; The admin build of the app: one page, packaged as a per-user install with the
; app's own icon. Built on the GitHub Actions windows runner.

#define AppName "M.Shaban Master"
#define AppVersion GetEnv("ADMIN_VERSION")
#if AppVersion == ""
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{9E2B7C14-3D6A-4F58-9A21-7C4E1B8D2F63}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=M.Shaban
AppPublisherURL=https://engmshabankfs-create.github.io/M.Shaban/
DefaultDirName={localappdata}\M.Shaban Master
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir=..\..\out
OutputBaseFilename=M.Shaban-Master-Setup-{#AppVersion}
SetupIconFile=admin.ico
UninstallDisplayIcon={app}\admin.ico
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
Source: "..\page\index.html"; DestDir: "{app}"; Flags: ignoreversion
Source: "M.Shaban Admin.cmd"; DestDir: "{app}"; DestName: "M.Shaban Master.cmd"; Flags: ignoreversion
Source: "README.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "admin.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\M.Shaban Master.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\admin.ico"; Flags: runminimized
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\M.Shaban Master.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\admin.ico"; Flags: runminimized; Tasks: desktopicon

[Run]
Filename: "{app}\M.Shaban Master.cmd"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent runminimized

[UninstallDelete]
Type: filesandordirs; Name: "{app}\data"
