# Afinstallerer BluetoothKeepAlive: stopper processen, fjerner Startup-genvejen
# og sletter mappen %LOCALAPPDATA%\BluetoothKeepAlive.
$dst = Join-Path $env:LOCALAPPDATA 'BluetoothKeepAlive'
$startup = [Environment]::GetFolderPath('Startup')

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -match 'BluetoothKeepAlive\.ps1' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Remove-Item (Join-Path $startup 'BluetoothKeepAlive.vbs') -Force -ErrorAction SilentlyContinue
Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'BluetoothKeepAlive afinstalleret.'