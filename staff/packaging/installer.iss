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
CloseApplications=yes
RestartApplications=no
; Only this app's own files are checked, not every exe on the machine.
CloseApplicationsFilter=M.Shaban.exe,index.html,M.Shaban.cmd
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

[Code]
// The Windows staff build is the staff page in an Edge/Chrome app window, started
// by M.Shaban.cmd with its own profile at {app}\data\profile. That window is the
// old copy, and Restart Manager cannot see it: the browser holds the profile
// folder, not one of the files this installer replaces. So it is closed here, by
// the profile path it was started with, before the first file is written. Only
// that window is closed; the staff member's own browser windows do not carry
// this profile argument and are left alone.
function CloseStaffWindow(): Boolean;
var
  ResultCode: Integer;
  ProfileDir: String;
  Script: String;
begin
  ProfileDir := ExpandConstant('{app}') + '\data\profile';
  Script :=
    '$pat = ''' + ProfileDir + '''.ToLower(); ' +
    'Get-CimInstance Win32_Process | ' +
    'Where-Object { $_.CommandLine -and $_.CommandLine.ToLower().Contains($pat) } | ' +
    'ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }';
  Result := Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "' + Script + '"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  // The window has to be gone before its files are replaced.
  Sleep(1200);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  CloseStaffWindow();
  Result := '';
end;
