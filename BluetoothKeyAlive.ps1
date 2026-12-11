# BluetoothKeyAlive - holder en stille lydstrøm åben, så Bluetooth-headsettet ikke kobler fra ved stilhed.
# Tray-ikon ved uret: højreklik for status, aktiver/deaktiver, log og afslut.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$dir   = $PSScriptRoot
$log   = Join-Path $dir 'keepalive.log'
$wav   = Join-Path $dir 'silence.wav'
$ico   = Join-Path $dir 'bt.ico'
$start = Get-Date

function Write-Log([string]$msg) {
    $line = "{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $msg
    Add-Content -Path $log -Value $line -Encoding utf8
    if ((Get-Item $log).Length -gt 200KB) {
        Move-Item $log "$log.old" -Force
        Add-Content -Path $log -Value $line -Encoding utf8
    }
}

function Get-AutostartPath {
    Join-Path ([Environment]::GetFolderPath('Startup')) 'BluetoothKeyAlive.lnk'
}
function Test-Autostart {
    Test-Path (Get-AutostartPath)
}
function Set-Autostart([bool]$on) {
    $lnk = Get-AutostartPath
    if ($on) {
        $sh = New-Object -ComObject WScript.Shell
        $s = $sh.CreateShortcut($lnk)
        $s.TargetPath = 'powershell.exe'
        $s.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "' + $PSCommandPath + '"'
        $s.WorkingDirectory = $dir
        $s.IconLocation = $ico
        $s.Description = 'BluetoothKeyAlive - holder Bluetooth-headset forbundet'
        $s.Save()
    } else {
        Remove-Item $lnk -Force -ErrorAction SilentlyContinue
    }
}

$player = New-Object System.Media.SoundPlayer $wav
$player.PlayLooping()

$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Icon = New-Object System.Drawing.Icon $ico
$notify.Text = 'BluetoothKeyAlive - holder headset forbundet'
$notify.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miStatus = $menu.Items.Add('Status: kører')
$miStatus.Enabled = $false
$miEnabled = $menu.Items.Add('Aktiveret')
$miEnabled.CheckOnClick = $true
$miEnabled.Checked = $true
$miAuto = $menu.Items.Add('Start automatisk')
$miAuto.CheckOnClick = $true
$miAuto.Checked = Test-Autostart
$miLog = $menu.Items.Add('Åbn log')
$miFolder = $menu.Items.Add('Åbn mappe')
$menu.Items.Add('-')
$miQuit = $menu.Items.Add('Afslut')
$notify.ContextMenuStrip = $menu

$miLog.Add_Click({ Start-Process notepad.exe $log })
$miFolder.Add_Click({ Start-Process explorer.exe $dir })
$miEnabled.Add_Click({
    if ($miEnabled.Checked) {
        $player.PlayLooping()
        Write-Log 'Aktiveret: stille lydstrøm startet.'
    } else {
        $player.Stop()
        Write-Log 'Deaktiveret: stille lydstrøm stoppet (headset kan koble fra ved stilhed).'
    }
})
$miAuto.Add_Click({
    Set-Autostart $miAuto.Checked
    if ($miAuto.Checked) { Write-Log 'Autostart slået til (genvej i Startup-mappen).' }
    else { Write-Log 'Autostart slået fra (genvej fjernet).' }
})
$miQuit.Add_Click({
    $player.Stop()
    $notify.Visible = $false
    Write-Log 'Afsluttet af bruger (tray-menu).'
    [System.Windows.Forms.Application]::Exit()
})

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 3600000
$timer.Add_Tick({
    $up = (Get-Date) - $start
    $miStatus.Text = 'Status: kører - oppetid {0:hh\:mm\:ss}' -f $up
    Write-Log ("Heartbeat: kører, oppetid {0}" -f $up)
})
$timer.Start()

Write-Log 'Startet (tray). Holder stille lydstrøm åben.'
[System.Windows.Forms.Application]::Run()