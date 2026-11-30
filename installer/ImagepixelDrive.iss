; Setup program for Imagepixel Drive. Built by build-installer.ps1 with Inno Setup 6.
; It installs the application with everything it needs: the .NET runtime is part of
; the published files, rclone is included, and WinFsp is installed if it is missing.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef WinFspMsi
  #define WinFspMsi "winfsp-2.1.25156.msi"
#endif

#define AppName "Imagepixel Drive"
#define AppExe "ImagepixelDrive.exe"
; the names the application uses, see SingleInstance.cs
#define AppMutex "ImagepixelDrive.SingleInstance"
#define QuitEvent "ImagepixelDrive.Quit"

[Setup]
AppId={{9F619676-897E-4D7D-8D14-E303EC6B2411}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Imagepixel
AppPublisherURL=https://github.com/imagepixel/imagepixel-drive
AppSupportURL=https://github.com/imagepixel/imagepixel-drive
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; no licence page here: the application shows its notes on use and liability at
; its first start, on Windows and on macOS alike
OutputDir=..\artifacts\installer
OutputBaseFilename=ImagepixelDrive-Setup-{#AppVersion}
SetupIconFile=..\src\ImagepixelDrive.App\Assets\app.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; WinFsp contains a driver, which needs administrator rights to install
PrivilegesRequired=admin
MinVersion=10.0.17763
; Setup ends a running application itself, see CloseRunningApplication below, so neither
; the question to close it by hand nor the Restart Manager is needed.
CloseApplications=no

[Languages]
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
german.AutoStart=Beim Start von Windows im Hintergrund starten (damit dein Laufwerk gleich da ist)
english.AutoStart=Start in the background when Windows starts (so that your drive is there right away)
german.Options=Optionen:
english.Options=Options:
german.InstallingWinFsp=WinFsp wird installiert (zeigt das Laufwerk an) ...
english.InstallingWinFsp=Installing WinFsp (shows the drive) ...

[Tasks]
Name: "autostart"; Description: "{cm:AutoStart}"; GroupDescription: "{cm:Options}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; restartreplace: a file that is still in use, by an application that Windows cannot end,
; is replaced at the next restart instead of stopping the setup with an error
Source: "..\artifacts\publish\*"; DestDir: "{app}"; Excludes: "*.pdb"; Flags: ignoreversion recursesubdirs createallsubdirs restartreplace uninsrestartdelete
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion restartreplace
Source: "..\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion restartreplace
Source: "..\NUTZUNGSHINWEISE.md"; DestDir: "{app}"; Flags: ignoreversion restartreplace
; the unmodified installer of the WinFsp project
Source: "..\.build\winfsp\{#WinFspMsi}"; DestDir: "{tmp}"; Flags: deleteafterinstall; Check: NeedsWinFsp

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Registry]
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "ImagepixelDrive"; ValueData: """{app}\{#AppExe}"" --minimized"; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "msiexec.exe"; Parameters: "/i ""{tmp}\{#WinFspMsi}"" /qn /norestart"; StatusMsg: "{cm:InstallingWinFsp}"; Check: NeedsWinFsp; Flags: waituntilterminated
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[Code]
// Ends a running application before its files are replaced or removed. First it is asked
// to end by itself: it then removes the drive and gives files that are not stored yet up
// to half a minute to reach the storage, so it gets a minute and a half. A version that
// does not know the request, or one that does not end in time, is ended by force together
// with rclone; files not stored by then stay in the cache and are stored at the next
// start. What still runs after that, because Windows waits in the middle of a call, keeps
// its files; they are replaced at the next restart.
procedure CloseRunningApplication;
var
  ResultCode, Waited: Integer;
begin
  if not CheckForMutexes('{#AppMutex}') then
    Exit;

  if Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "try { [void][System.Threading.EventWaitHandle]::OpenExisting(''{#QuitEvent}'').Set(); exit 0 } catch { exit 1 }"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode) and (ResultCode = 0) then
  begin
    Waited := 0;
    while CheckForMutexes('{#AppMutex}') and (Waited < 90000) do
    begin
      Sleep(250);
      Waited := Waited + 250;
    end;
  end;

  if CheckForMutexes('{#AppMutex}') then
  begin
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /T /IM {#AppExe}', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Waited := 0;
    while CheckForMutexes('{#AppMutex}') and (Waited < 5000) do
    begin
      Sleep(250);
      Waited := Waited + 250;
    end;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  CloseRunningApplication;
  Result := '';
end;

function InitializeUninstall: Boolean;
begin
  CloseRunningApplication;
  Result := True;
end;

// WinFsp records its installation folder in the 32-bit view of the registry.
function NeedsWinFsp: Boolean;
var
  InstallDir: String;
begin
  Result := True;
  if RegQueryStringValue(HKLM32, 'SOFTWARE\WinFsp', 'InstallDir', InstallDir) then
    Result := not FileExists(AddBackslash(InstallDir) + 'bin\winfsp-x64.dll');
end;
