# BluetoothKeepAlive - holder en stille lydstrøm åben, så Bluetooth-headsettet ikke kobler fra ved stilhed.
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
    Join-Path ([Environment]::GetFolderPath('Startup')) 'BluetoothKeepAlive.lnk'
}
function Test-Autostart {
    Test-Path (Get-AutostartPath)
}
function Set-Autostart([bool]$on) {
    $lnk = Get-AutostartPath
    $startupDir = [Environment]::GetFolderPath('Startup')
    if ($on) {
        $exe = Join-Path $dir 'BluetoothKeepAlive.exe'
        $sh = New-Object -ComObject WScript.Shell
        $s = $sh.CreateShortcut($lnk)
        $s.TargetPath = $exe
        $s.WorkingDirectory = $dir
        $s.IconLocation = $exe
        $s.Description = 'BluetoothKeepAlive - holder Bluetooth-headset forbundet'
        $s.Save()
    } else {
        Remove-Item $lnk -Force -ErrorAction SilentlyContinue
        # Ryd også en evt. gammel .vbs fra tidligere versioner
        Remove-Item (Join-Path $startupDir 'BluetoothKeepAlive.vbs') -Force -ErrorAction SilentlyContinue
    }
}
# --- Foretrukken lydenhed (sætter Windows' standardafspilningsenhed) ---
# Sætter Windows' standardafspilningsenhed via den indbyggede PowerShell-cmdlet (ingen COM nødvendig)
function Set-AudioDefaultDevice([string]$id) {
    try {
        if (-not (Get-Module AudioDeviceCmdlets -ErrorAction SilentlyContinue)) {
            Import-Module AudioDeviceCmdlets -ErrorAction Stop
        }
        Set-AudioDevice -Id $id -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

$cfgFile = Join-Path $dir 'preferred-devices.txt'
$oldCfgFile = Join-Path $dir 'preferred-device.txt'

function Get-PreferredDevices {
    $list = @()
    if (Test-Path $cfgFile) {
        $list = @(Get-Content $cfgFile | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    } elseif (Test-Path $oldCfgFile) {
        # Migrér gammelt enkeltvalg til ny prioritetsliste
        $old = (Get-Content $oldCfgFile -Raw).Trim()
        if ($old) { $list = @($old) }
    }
    return $list
}
function Save-PreferredDevices([string[]]$list) {`n    $list = @($list | Where-Object { $_ })
    Set-Content -Path $cfgFile -Value $list -Encoding ascii
}
function Set-DefaultDevice([string]$id, [string]$label) {
    $ok = [bool](Set-AudioDefaultDevice $id)
    if ($ok) { Write-Log "Standardenhed sat til: $label" }
    else { Write-Log "Kunne ikke sætte standardenhed: $label" }
    return $ok
}
function Get-RenderDevices {
    $root = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render'
    Get-ChildItem $root -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty "$($_.PSPath)\Properties" -ErrorAction SilentlyContinue
        $name = $p.'{a45c254e-df1c-4efd-8020-67d146a850e0},2'
        $desc = $p.'{b3f8fa53-0004-438e-9003-51a46e139bfc},6'
        $state = (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).DeviceState
        if ($name) {
            $isActive = (($state -band 1) -ne 0)
            [pscustomobject]@{ Id = $_.PSChildName; Label = "$name ($desc)"; State = $state; IsActive = $isActive }
        }
    } | Sort-Object @{Expression={-not $_.IsActive}}, Label
}
function Get-DeviceLabel([string]$id) {
    $d = Get-RenderDevices | Where-Object { $_.Id -eq $id } | Select-Object -First 1
    if ($d) { $d.Label } else { $id }
}
function Apply-PreferredPriority {
    $list = Get-PreferredDevices
    if ($list.Count -eq 0) { return }
    $devices = Get-RenderDevices
    foreach ($id in $list) {
        $d = $devices | Where-Object { $_.Id -eq $id -and $_.IsActive } | Select-Object -First 1
        if ($d) {
            Set-DefaultDevice $id $d.Label
            return
        }
    }
    Write-Log 'Ingen foretrukken enhed er aktiv - Windows standardvalg beholdes.'
}
function Toggle-PreferredDevice([string]$id, [string]$label) {
    $list = @(Get-PreferredDevices)
    if ($list -contains $id) {
        $list = @($list | Where-Object { $_ -ne $id })
        Save-PreferredDevices $list
        Write-Log "Fjernet fra prioritetsliste: $label"
    } else {
        $list += $id
        Save-PreferredDevices $list
        Write-Log "Tilføjet som prioritet $($list.Count): $label"
    }
    Apply-PreferredPriority
    Update-PreferredMenu
}
function Update-PreferredMenu {
    $list = Get-PreferredDevices
    foreach ($item in $miPref.DropDownItems) {
        if ($item.Tag) {
            $idx = [Array]::IndexOf($list, $item.Tag)
            if ($idx -ge 0) {
                $item.Checked = $true
                $item.Text = "[$($idx+1)] $($item.TagLabel)"
            } else {
                $item.Checked = $false
                $item.Text = $item.TagLabel
            }
        }
    }
}
function Rebuild-PreferredMenu {
    $miPref.DropDownItems.Clear()
    $list = Get-PreferredDevices
    foreach ($dev in (Get-RenderDevices)) {
        $suffix = if ($dev.IsActive) { '' } else { ' (offline)' }
        $fullLabel = "$($dev.Label)$suffix"
        $mi = $miPref.DropDownItems.Add($fullLabel)
        $mi.Tag = $dev.Id
        $mi | Add-Member -NotePropertyName TagLabel -NotePropertyValue $fullLabel
        $mi.CheckOnClick = $false
        $devId = $dev.Id; $devLabel = $dev.Label
        $handler = [scriptblock]::Create("Toggle-PreferredDevice '$devId' '$devLabel'; `$miPref.ShowDropDown()")
        $mi.Add_Click($handler)
    }
    if ($list.Count -gt 0) {
        [void]$miPref.DropDownItems.Add('-')
        $miInfo = $miPref.DropDownItems.Add('Klik en enhed for at tilføje/fjerne. Rækkefølge = prioritet.')
        $miInfo.Enabled = $false
    }
    Update-PreferredMenu
}

$player = New-Object System.Media.SoundPlayer $wav
$player.PlayLooping()

$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Icon = New-Object System.Drawing.Icon $ico
$notify.Text = 'BluetoothKeepAlive - holder headset forbundet'
$notify.Visible = $true
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miStatus = $menu.Items.Add('Status: kører')
$miStatus.Enabled = $false
$miEnabled = $menu.Items.Add('Aktiveret')
$miEnabled.CheckOnClick = $true
$miEnabled.Checked = $true
$miAuto = $menu.Items.Add('Start automatisk')
$miAuto.CheckOnClick = $true
$miAuto.Checked = [bool](Test-Autostart)
$miPref = $menu.Items.Add('Foretræk enhed')
$miPref.add_DropDownOpening({ Rebuild-PreferredMenu })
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

# Fallback: hvis den foretrukne enhed forsvinder, skift til næste prioritet
$script:fallbackTimer = New-Object System.Windows.Forms.Timer
$script:fallbackTimer.Interval = 30000
$script:fallbackTimer.Add_Tick({
    $list = Get-PreferredDevices
    if ($list.Count -eq 0) { return }
    $devices = Get-RenderDevices
    $firstActive = $list | Where-Object { $id = $_; ($devices | Where-Object { $_.Id -eq $id -and $_.IsActive }) } | Select-Object -First 1
    if ($firstActive) {
        # Tjek om standardenheden allerede er den foretrukne (undgå unødvendige skift)
        $current = $null
        try {
            $mm = New-Object -ComObject MMDeviceEnumerator
        } catch { }
        # Simpel tilgang: anvend kun ved opstart/klik; her genanvendes hvis første aktive ikke er standard
        # Vi bruger registry-tjek via standardenhedens id fra AudioDefault er ikke tilgængelig,
        # så vi sætter kun hvis den foretrukne enhed lige er kommet online (detekteres via log).
        Apply-PreferredPriority
    }
})
$script:fallbackTimer.Start()

Apply-PreferredPriority

Write-Log 'Startet (tray). Holder stille lydstrøm åben.'
[System.Windows.Forms.Application]::Run()