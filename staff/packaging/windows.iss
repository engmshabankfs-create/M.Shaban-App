; M.Shaban staff build - Windows installer (Inno Setup 6), the real program
;
; The staff app used to be the page in a browser window started by a .cmd file.
; It is a Flutter program now, built from staff-app, and this installs it the
; way the student app installs: per machine, so Windows asks for permission,
; with the app itself opening again when the installer is done.
;
; The AppId is new on purpose. The old build was a per-user install under
; %localappdata%, and Inno cannot turn one of those into a per-machine install
; under the same id: it would either refuse or leave two entries behind. The
; old copy is uninstalled first, in [Code], so there is only ever one.

#define AppName "M.Shaban Staff"
#define AppVersion GetEnv("STAFF_VERSION")
#if AppVersion == ""
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{B7D1F4A2-3C55-4E18-9A6B-0F2C7D4E1A93}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=M.Shaban
AppPublisherURL=https://engmshabankfs-create.github.io/M.Shaban/
DefaultDirName={autopf}\M.Shaban Staff
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir=..\..\out
OutputBaseFilename=M.Shaban-Staff-Setup-{#AppVersion}
SetupIconFile=staff.ico
UninstallDisplayIcon={app}\staff.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; The same choice the student app makes: a machine-wide install, so Windows
; asks for permission once and the app is there for every account.
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
RestartApplications=no
CloseApplicationsFilter=staff.exe,index.html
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
Name: "{group}\{#AppName}"; Filename: "{app}\staff.exe"; WorkingDir: "{app}"; IconFilename: "{app}\staff.ico"
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\staff.exe"; WorkingDir: "{app}"; IconFilename: "{app}\staff.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\staff.exe"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}\data"

[Code]
// The copy this replaces: the page in a browser window, installed per user
// under %localappdata%\M.Shaban Staff by the old installer. It is uninstalled
// here, quietly, before anything is written - otherwise the staff member ends
// up with two shortcuts and two entries in Add or remove programs.
function RemoveOldBuild(): String;
var
  ResultCode: Integer;
  OldUninstaller: String;
begin
  Result := '';
  OldUninstaller := ExpandConstant('{localappdata}\M.Shaban Staff\unins000.exe');
  if not FileExists(OldUninstaller) then exit;
  if Exec(OldUninstaller, '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART',
          '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then begin
    Sleep(1500);
    Result := '';
  end else begin
    Result := 'The older staff build could not be removed. Uninstall "M.Shaban" from Add or remove programs, then run this again.';
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := RemoveOldBuild();
end;
