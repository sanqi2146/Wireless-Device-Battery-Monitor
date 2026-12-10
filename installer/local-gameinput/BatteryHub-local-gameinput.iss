; Local-only BatteryHub GameInput build. Independent AppId/install directory/uninstall entry.
; Built by build-local-gameinput.ps1.

#ifndef AppVersion
  #define AppVersion "1.1.1"
#endif
#define Root "..\.."

[Setup]
AppId={{BDC0EFAD-9C5C-49E5-BF30-2D394D195CBE}}
AppName=BatteryHub GameInput Local
AppVersion={#AppVersion}
AppVerName=BatteryHub GameInput Local {#AppVersion} (no HSC)
AppComments=Local GameInput build; HeadsetControl excluded; release updates disabled.
AppPublisher=BatteryHub contributors
DefaultDirName={autopf}\BatteryHub GameInput Local
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#Root}\dist
OutputBaseFilename=BatteryHub-GameInputLocal-Setup-{#AppVersion}-nohsc
SetupIconFile={#Root}\res\app.ico
UninstallDisplayIcon={app}\BatteryHub.exe
UninstallDisplayName=BatteryHub GameInput Local
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=no
ShowLanguageDialog=auto

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimp"; MessagesFile: "..\Languages\ChineseSimplified.isl"

[CustomMessages]
english.AutostartTask=Start BatteryHub GameInput Local when I sign in to Windows
chinesesimp.AutostartTask=登录 Windows 时启动 BatteryHub GameInput Local

[Tasks]
Name: "autostart"; Description: "{cm:AutostartTask}"

[Files]
Source: "{#Root}\BatteryHub.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Root}\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "{#Root}\installer\local-gameinput\THIRD_PARTY_NOTICES-local.txt"; DestDir: "{app}"; DestName: "THIRD_PARTY_NOTICES.txt"; Flags: ignoreversion

[InstallDelete]
; This local build does not bundle HeadsetControl. Remove it if a previous build left it behind.
Type: files; Name: "{app}\headsetcontrol.exe"

[Icons]
Name: "{autoprograms}\BatteryHub GameInput Local"; Filename: "{app}\BatteryHub.exe"

[Run]
Filename: "{app}\BatteryHub.exe"; Description: "Start BatteryHub GameInput Local now"; Flags: nowait postinstall skipifsilent; Check: not IsUpdate

[UninstallRun]
Filename: "{app}\BatteryHub.exe"; Parameters: "--quit"; Flags: runhidden waituntilterminated; RunOnceId: "QuitGameInputLocal"

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunValue = 'BatteryHubGameInputLocal';

function IsUpdate(): Boolean;
begin
  Result := ExpandConstant('{param:WBUPDATE|0}') = '1';
end;

function QuitRunningApp(): Boolean;
var
  Code: Integer;
begin
  Result := True;
  if FileExists(ExpandConstant('{app}\BatteryHub.exe')) then
    Result := Exec(ExpandConstant('{app}\BatteryHub.exe'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if IsUpdate() and not QuitRunningApp() then
    Result := 'BatteryHub GameInput Local could not close. Close it and try updating again.';
end;

function InstalledRunValue(): String;
begin
  Result := '"' + ExpandConstant('{app}\BatteryHub.exe') + '"';
end;

procedure RemoveOwnAutostart();
var
  Value: String;
begin
  if RegQueryStringValue(HKCU, RunKey, RunValue, Value) and (CompareText(Value, InstalledRunValue()) = 0) then
    RegDeleteValue(HKCU, RunKey, RunValue);
end;

function CanWriteTo(Dir: String): Boolean;
var
  Parent, Probe: String;
begin
  Dir := RemoveBackslashUnlessRoot(Dir);
  if DirExists(Dir) then
  begin
    Probe := AddBackslash(Dir) + '~batterygameinput-write-test.tmp';
    Result := SaveStringToFile(Probe, '', False);
    DeleteFile(Probe);
    exit;
  end;
  Parent := Dir;
  while not DirExists(Parent) do
  begin
    if ExtractFileDir(Parent) = Parent then
    begin
      Result := False;
      exit;
    end;
    Parent := ExtractFileDir(Parent);
  end;
  Probe := AddBackslash(Parent) + '~batterygameinput-write-test';
  Result := CreateDir(Probe);
  if Result then
    RemoveDir(Probe);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and not WizardSilent() and not CanWriteTo(WizardDirValue()) then
  begin
    if IsAdminInstallMode() then
      MsgBox('Setup cannot create or write to this folder:' + #13#10 + WizardDirValue() + #13#10#13#10 +
        'Please choose a different folder.', mbError, MB_OK)
    else
      MsgBox('Your account cannot create or write to this folder without administrator rights:' + #13#10 +
        WizardDirValue() + #13#10#13#10 +
        'Choose a folder you own, or close Setup, run it again and pick "Install for all users".', mbError, MB_OK);
    Result := False;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if (CurStep = ssInstall) and not IsUpdate() then
    QuitRunningApp();
  if (CurStep = ssPostInstall) and not IsUpdate() then
  begin
    if WizardIsTaskSelected('autostart') then
      RegWriteStringValue(HKCU, RunKey, RunValue, InstalledRunValue())
    else
      RemoveOwnAutostart();
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
    RemoveOwnAutostart();
end;
