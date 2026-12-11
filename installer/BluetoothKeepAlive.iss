; BluetoothKeepAlive - Inno Setup script
; Byg med: ISCC.exe installer\BluetoothKeepAlive.iss

#define MyAppName "BluetoothKeepAlive"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Daniel Aundal"
#define MyAppExeName "BluetoothKeepAlive.ps1"

[Setup]
AppId={{8F3A2B1C-4D5E-6F70-8192-A3B4C5D6E7F8}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={localappdata}\BluetoothKeepAlive
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=BluetoothKeepAlive-Setup
SetupIconFile=setup.ico
UninstallDisplayIcon={app}\bt.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible

[Languages]
Name: "danish"; MessagesFile: "compiler:Languages\Danish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "autostart"; Description: "Start ved login (anbefalet)"; GroupDescription: "Opstart:"; Flags: checkedonce

[Files]
Source: "..\BluetoothKeepAlive.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\launcher\BluetoothKeepAlive.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\bt.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\silence.wav"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\stop.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\install-module.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\BluetoothKeepAlive"; Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""{app}\BluetoothKeepAlive.ps1"""; WorkingDir: "{app}"; IconFilename: "{app}\bt.ico"
Name: "{group}\Afinstaller BluetoothKeepAlive"; Filename: "{uninstallexe}"
Name: "{userstartup}\BluetoothKeepAlive"; Filename: "{app}\BluetoothKeepAlive.exe"; WorkingDir: "{app}"; IconFilename: "{app}\bt.ico"; Tasks: autostart

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\install-module.ps1"""; Flags: runhidden waituntilterminated; Description: "Installerer AudioDeviceCmdlets-modul"
[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\install-module.ps1"""; Flags: runhidden waituntilterminated; Description: "Installerer AudioDeviceCmdlets-modul"
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""{app}\BluetoothKeepAlive.ps1"""; Description: "Start BluetoothKeepAlive nu"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\stop.ps1"""; Flags: runhidden; RunOnceId: "StopBluetoothKeepAlive"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
procedure CurStepChanged(CurStep: TSetupStep);
var
  VBSPath, StartupPath, Content: String;
begin
  if CurStep = ssPostInstall then begin
    StartupPath := ExpandConstant('{userstartup}');
    VBSPath := StartupPath + '\BluetoothKeepAlive.vbs';
    Content := 'CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""' + ExpandConstant('{app}') + '\BluetoothKeepAlive.ps1""", 0, False';
    SaveStringToFile(VBSPath, Content, False);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  VBSPath: String;
begin
  if CurUninstallStep = usPostUninstall then begin
    VBSPath := ExpandConstant('{userstartup}') + '\BluetoothKeepAlive.vbs';
    DeleteFile(VBSPath);
  end;
end;