; BluetoothKeyAlive - Inno Setup script
; Byg med: ISCC.exe installer\BluetoothKeyAlive.iss

#define MyAppName "BluetoothKeyAlive"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Daniel Aundal"
#define MyAppExeName "BluetoothKeyAlive.ps1"

[Setup]
AppId={{8F3A2B1C-4D5E-6F70-8192-A3B4C5D6E7F8}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={localappdata}\BluetoothKeyAlive
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=BluetoothKeyAlive-Setup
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
Source: "..\BluetoothKeyAlive.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\bt.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\silence.wav"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\stop.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\BluetoothKeyAlive"; Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""{app}\BluetoothKeyAlive.ps1"""; WorkingDir: "{app}"; IconFilename: "{app}\bt.ico"
Name: "{group}\Afinstaller BluetoothKeyAlive"; Filename: "{uninstallexe}"
Name: "{userstartup}\BluetoothKeyAlive"; Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""{app}\BluetoothKeyAlive.ps1"""; WorkingDir: "{app}"; IconFilename: "{app}\bt.ico"; Tasks: autostart

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""{app}\BluetoothKeyAlive.ps1"""; Description: "Start BluetoothKeyAlive nu"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\stop.ps1"""; Flags: runhidden; RunOnceId: "StopBluetoothKeyAlive"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"