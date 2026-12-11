# Installerer BluetoothKeepAlive: kopierer filer til %LOCALAPPDATA%\BluetoothKeepAlive
# og opretter en genvej i Startup-mappen, så programmet starter ved login.
$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot
$dst = Join-Path $env:LOCALAPPDATA 'BluetoothKeepAlive'
New-Item -ItemType Directory -Force $dst | Out-Null

foreach ($f in 'BluetoothKeepAlive.ps1','bt.ico','silence.wav') {
    Copy-Item (Join-Path $src $f) (Join-Path $dst $f) -Force
}

$startup = [Environment]::GetFolderPath('Startup')
$vbs = 'CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""' + (Join-Path $dst 'BluetoothKeepAlive.ps1') + '""", 0, False'
Set-Content (Join-Path $startup 'BluetoothKeepAlive.vbs') $vbs -Encoding ascii

Start-Process wscript.exe "`"$(Join-Path $startup 'BluetoothKeepAlive.vbs')`""
Write-Host "BluetoothKeepAlive installeret og startet. Se efter Bluetooth-ikonet ved uret."