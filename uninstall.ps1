# Afinstallerer BluetoothKeyAlive: stopper processen, fjerner Startup-genvejen
# og sletter mappen %LOCALAPPDATA%\BluetoothKeyAlive.
$dst = Join-Path $env:LOCALAPPDATA 'BluetoothKeyAlive'
$startup = [Environment]::GetFolderPath('Startup')

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -match 'BluetoothKeyAlive\.ps1' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Remove-Item (Join-Path $startup 'BluetoothKeyAlive.vbs') -Force -ErrorAction SilentlyContinue
Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'BluetoothKeyAlive afinstalleret.'