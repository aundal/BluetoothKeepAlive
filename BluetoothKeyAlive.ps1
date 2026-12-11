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
    Join-Path ([Environment]::GetFolderPath('Startup')) 'BluetoothKeyAlive.vbs'
}
function Test-Autostart {
    Test-Path (Get-AutostartPath)
}
function Set-Autostart([bool]$on) {
    $vbs = Get-AutostartPath
    if ($on) {
        $line = 'CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File ""' + $PSCommandPath + '""", 0, False'
        Set-Content -Path $vbs -Value $line -Encoding ascii
    } else {
        Remove-Item $vbs -Force -ErrorAction SilentlyContinue
        # Ryd også en evt. gammel .lnk fra tidligere versioner
        Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'BluetoothKeyAlive.lnk') -Force -ErrorAction SilentlyContinue
    }
}
# --- Foretrukken lydenhed (sætter Windows' standardafspilningsenhed) ---
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class AudioDefault {
    [ComImport, Guid("870A0365-AA1D-4FBA-9454-9F8D2B1A1E5C"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPolicyConfig {
        int GetMixFormat();
        int GetDeviceFormat();
        int ResetDeviceFormat();
        int SetDeviceFormat();
        int GetProcessingPeriod();
        int SetProcessingPeriod();
        int GetShareMode();
        int SetShareMode();
        int GetPropertyValue();
        int SetPropertyValue();
        int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
        int SetEndpointVisibility();
    }
    [ComImport, Guid("F8679F50-850A-41CF-9C72-430F290F0F0D")]
    class PolicyConfigClient { }
    public static int SetDefault(string id) {
        var pc = (IPolicyConfig)new PolicyConfigClient();
        int hr = 0;
        hr = pc.SetDefaultEndpoint(id, 0); if (hr != 0) return hr;
        hr = pc.SetDefaultEndpoint(id, 1); if (hr != 0) return hr;
        hr = pc.SetDefaultEndpoint(id, 2); if (hr != 0) return hr;
        return 0;
    }
}
'@ -ErrorAction SilentlyContinue

$cfgFile = Join-Path $dir 'preferred-device.txt'
function Get-PreferredDeviceId {
    if (Test-Path $cfgFile) { (Get-Content $cfgFile -Raw).Trim() } else { '' }
}
function Set-PreferredDevice([string]$id, [string]$label) {
    Set-Content -Path $cfgFile -Value $id -Encoding ascii
    $hr = [AudioDefault]::SetDefault($id)
    if ($hr -eq 0) { Write-Log "Foretrukken enhed sat til: $label" }
    else { Write-Log "Kunne ikke sætte standardenhed (HRESULT 0x{0:X8}): $label" -f $hr }
}
function Get-RenderDevices {
    $root = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render'
    Get-ChildItem $root -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty "$($_.PSPath)\Properties" -ErrorAction SilentlyContinue
        $name = $p.'{a45c254e-df1c-4efd-8020-67d146a850e0},2'
        $desc = $p.'{b3f8fa53-0004-438e-9003-51a46e139bfc},6'
        $state = (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).DeviceState
        if ($name) {
            [pscustomobject]@{ Id = $_.PSChildName; Label = "$name ($desc)"; State = $state }
        }
    } | Where-Object { $_.State -band 1 } | Sort-Object Label
}
function Update-PreferredMenu {
    $prefId = Get-PreferredDeviceId
    foreach ($item in $miPref.DropDownItems) {
        if ($item.Tag) { $item.Checked = ($item.Tag -eq $prefId) }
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
$miPref = $menu.Items.Add('Foretræk enhed')
$miPref.add_DropDownOpening({ Update-PreferredMenu })
$miLog = $menu.Items.Add('Åbn log')
$miFolder = $menu.Items.Add('Åbn mappe')
[void]$menu.Items.Add('-')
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
foreach ($dev in (Get-RenderDevices)) {
    $mi = $miPref.DropDownItems.Add($dev.Label)
    $mi.Tag = $dev.Id
    $mi.CheckOnClick = $false
    $label = $dev.Label; $id = $dev.Id
    $mi.Add_Click({ Set-PreferredDevice $id $label; Update-PreferredMenu })
}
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

$pref = Get-PreferredDeviceId
if ($pref) {
    $found = Get-RenderDevices | Where-Object { $_.Id -eq $pref }
    if ($found) { Set-PreferredDevice $pref $found.Label }
    else { Write-Log 'Foretrukken enhed ikke tilgængelig ved opstart - springer over.' }
}
Write-Log 'Startet (tray). Holder stille lydstrøm åben.'
[System.Windows.Forms.Application]::Run()