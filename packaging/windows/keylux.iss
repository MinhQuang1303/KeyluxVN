; Build with packaging/windows/build-installer.ps1.
#ifndef AppVersion
  #error AppVersion is required
#endif
#ifndef SourceDir
  #define SourceDir "..\..\target\release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\dist"
#endif
#ifndef IconFile
  #define IconFile "..\..\dist\Keylux-VN.ico"
#endif

[Setup]
AppId={{9379B0F9-95E5-4A9F-A4E5-81D4D16A4812}
AppName=Keylux VN
AppVersion={#AppVersion}
AppVerName=Keylux VN {#AppVersion}
AppPublisher=Do Minh Quang
AppPublisherURL=https://github.com/MinhQuang1303/KeyluxVN
AppSupportURL=https://github.com/MinhQuang1303/KeyluxVN/issues
AppUpdatesURL=https://github.com/MinhQuang1303/KeyluxVN/releases
DefaultDirName={localappdata}\Programs\Keylux VN
DefaultGroupName=Keylux VN
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#OutputDir}
OutputBaseFilename=Keylux-VN-Setup-x64
SetupIconFile={#IconFile}
UninstallDisplayIcon={app}\KeyluxVN.exe
UninstallDisplayName=Keylux VN
CloseApplications=yes
CloseApplicationsFilter=KeyluxVN.exe
RestartApplications=no
AppMutex=Local\KeyluxVN.Gui.1.0.0
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
LicenseFile=..\..\LICENSE-MIT
VersionInfoVersion={#AppVersion}
VersionInfoCompany=Do Minh Quang
VersionInfoDescription=Phan mem dieu khien LED RGB ban phim Keylux VN
VersionInfoProductName=Keylux VN
VersionInfoProductVersion={#AppVersion}
VersionInfoCopyright=Developed and maintained by Do Minh Quang

[Languages]
Name: "vietnamese"; MessagesFile: "compiler:Default.isl,Vietnamese.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Tạo lối tắt trên &màn hình nền"; GroupDescription: "Lối tắt:"; Flags: unchecked
Name: "startup"; Description: "Khởi động Keylux VN cùng &Windows khi đăng nhập"; GroupDescription: "Tùy chọn khởi động:"; Flags: unchecked

[Dirs]
Name: "{code:GetKeyluxDataDir}\content\effects"; Flags: uninsneveruninstall
Name: "{code:GetKeyluxDataDir}\content\animations"; Flags: uninsneveruninstall

[Files]
Source: "{#SourceDir}\KeyluxVN.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\effects\*.rhai"; DestDir: "{app}\effects"; Flags: ignoreversion
Source: "..\..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\docs\*.md"; DestDir: "{app}\docs"; Flags: ignoreversion
Source: "..\..\LICENSE-MIT"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\LICENSE-APACHE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\crates\aula-app\assets\OFL.txt"; DestDir: "{app}\licenses"; DestName: "NotoSans-OFL.txt"; Flags: ignoreversion
Source: "..\..\crates\aula-app\assets\NotoSans-Vietnamese.ttf"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "installed.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Keylux VN"; Filename: "{app}\KeyluxVN.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Keylux VN"; Filename: "{app}\KeyluxVN.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\KeyluxVN.exe"; Description: "Khởi chạy Keylux VN"; Flags: nowait postinstall skipifsilent

[Code]
const
  SignInSuffix = ' --sign-in';
  RunSubKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunValueName = 'Keylux VN';

var
  DeleteUserData: Boolean;

function GetKeyluxDataDir(Param: String): String;
var
  TestAppData: String;
begin
  TestAppData := GetEnv('KEYLUX_TEST_APPDATA');
  if TestAppData <> '' then
    Result := AddBackslash(TestAppData) + 'keylux-vn'
  else
    Result := ExpandConstant('{userappdata}\keylux-vn');
end;

function HasCommandLineParameter(const Parameter: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Parameter) = 0 then
    begin
      Result := True;
      Exit;
    end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Command: String;
  StartupCmd: String;
begin
  if CurStep = ssPostInstall then
  begin
    StartupCmd := '"' + ExpandConstant('{app}\KeyluxVN.exe') + '"' + SignInSuffix;
    if WizardIsTaskSelected('startup') then
      RegWriteStringValue(HKCU, RunSubKey, RunValueName, StartupCmd)
    else if RegQueryStringValue(HKCU, RunSubKey, RunValueName, Command) then
      if Command <> '' then
        RegWriteStringValue(HKCU, RunSubKey, RunValueName, StartupCmd);
  end;
end;

function InitializeUninstall: Boolean;
begin
  Result := True;
  DeleteUserData := False;

  if not DirExists(GetKeyluxDataDir('')) then
    Exit;

  if HasCommandLineParameter('/DELETEDATA') then
  begin
    DeleteUserData := True;
    Exit;
  end;
  if HasCommandLineParameter('/KEEPDATA') then
    Exit;

  DeleteUserData :=
    MsgBox(
      'Bạn có muốn xóa toàn bộ cài đặt, hiệu ứng và hoạt ảnh cá nhân của Keylux VN?' + #13#10 + #13#10 +
      'Chọn Không để giữ lại dữ liệu trong %APPDATA%\keylux-vn.',
      mbConfirmation,
      MB_YESNO or MB_DEFBUTTON2
    ) = IDYES;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Command, InstalledCommand, UserDataPath: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    if RegQueryStringValue(HKCU, RunSubKey, RunValueName, Command) then
    begin
      InstalledCommand := '"' + ExpandConstant('{app}\KeyluxVN.exe') + '"';
      if (CompareText(Command, InstalledCommand) = 0) or
         (CompareText(Command, InstalledCommand + SignInSuffix) = 0) then
        RegDeleteValue(HKCU, RunSubKey, RunValueName);
    end;

    if DeleteUserData then
    begin
      UserDataPath := GetKeyluxDataDir('');
      if DirExists(UserDataPath) and not DelTree(UserDataPath, True, True, True) then
        MsgBox(
          'Không thể xóa hết dữ liệu cá nhân. Bạn có thể xóa thủ công thư mục:' + #13#10 + UserDataPath,
          mbError,
          MB_OK
        );
    end;
  end;
end;
