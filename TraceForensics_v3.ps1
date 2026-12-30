#requires -Version 5.1

[CmdletBinding()]
param(
    [switch]$NoBanner,
    [switch]$AutoScan,
    [string]$OutputDirectory,
    [string]$CaseNumber,
    [string]$Operator,
    [datetime]$Since
)

$script:SinceOverride = $PSBoundParameters['Since']
if (-not $OutputDirectory) {
    $root = if ($PSScriptRoot) { $PSScriptRoot } else { $env:ProgramData }
    $OutputDirectory = Join-Path $root 'TraceForensics-Reports'
}

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

$script:App = 'TRACE FORENSICS'
$script:Version = '4.3.0'
$script:Volumes = @()
$script:LastScan = $null
$script:Reports = @()
$script:SupportsVT = $false


function Initialize-Console {
    try { $script:SupportsVT = [bool]($Host.UI.SupportsVirtualTerminal) } catch { $script:SupportsVT = $false }
    try {
        if ($Host.UI.RawUI.WindowSize.Width -lt 120) {
            $size = $Host.UI.RawUI.WindowSize
            $size.Width = 120
            $Host.UI.RawUI.WindowSize = $size
        }
    } catch {}
}

function Write-Color {
    param(
        [Parameter(Mandatory)][string]$Text,
        [string]$Color = 'White',
        [switch]$NoNewline
    )
    if ($NoNewline) { Write-Host $Text -ForegroundColor $Color -NoNewline }
    else { Write-Host $Text -ForegroundColor $Color }
}

function Write-Rule {
    param([string]$Color = 'DarkBlue', [int]$Width = 88)
    Write-Host ('  ' + ([char]0x2500).ToString() * $Width) -ForegroundColor $Color
}

$script:Art = @(
'..............c.....................................................................................................',
'......ccc....cr.....................................cccccccc........................................cc..............',
'...cccrrrrcccr...................................cccrrrrrrr........................................crr..............',
'.ccr...rrr..r...................................crr..rr.............................................r...............',
'.rr....rrr......................................rr...rr.............................................................',
'cr.....rr.....c..c....ccc......c......c........cr...crr........c.....c..c....c.....c...c......c...........cc.....cc.',
'rrr....rr...ccrrcr..ccrrrr...ccrr...ccrr.......rr...rr.......ccrr..ccrrcrr.ccrr..ccr.ccrr...ccrr..ccc....crr....crrr',
'rrr....rr..crrrrrr.cr..rr...cr.rr..cr.rr.......rrr..rr.....ccr.rrrcrrrrrr.rr.rr.crrrrrrr...cr.rrrcrrr..ccrrrr..cr.r.',
'rr....crr....rr...rrr..rr..cr..r...rr.rr.......rrr.crrrcc..rr..rrr..rr...rr..rr..rrrr.rr...rr...r.rr...rr..r..cr....',
'......rr....crr...rr...rr..rr.....cr.rr............rrrrr..cr...rrr.crr...rr.cr...rrr..rr...rrr....rr..crr.....rrr...',
'......rr....rr....rr..crr..rr.....rrrr.............rr.....rr...rr..rr....rrrr....rr..cr....rrrr...rr..rr.......rrr..',
'......rr....rr...crr..rr..crr.....rrr..............rr....crr...rr..rr...crrr.....rr..rr.....rrr..crr..rr........rrr.',
'.....cr.....rr...rrr.crr.crrr...ccrr...cc..........rr....rrr..crr..rr...rrr...c..rr..rr.ccc..rr..rr..crr...ccc...rr.',
'....crr..c.crr...rrrrrrrrrrrr.ccr.rrr.cr..........crr....rrr..rr..crr...rrr.ccr.cr...rrrrrr..rr..rrrcrrrr.crrr..cr..',
'..ccrrrrcr.rr....rrrr.rrr.rrrrrr..rrrrr...........rr......rrrcr...rr.....rrrrr..rr...rrr.rrrcr...rrr..rrrrr.rrrcr...',
'...........r......r...r....rrr.....rr............cr.......rrr.....r.......rr....r....r....rr.....rr....rr....rrr....',
'..............................................cccr..................................................................',
'.............................................crrr...................................................................'
)

function Show-Banner {
    Clear-Host
    $e = [char]27; $up = [string][char]0x2580; $down = [string][char]0x2584
    $rgb = @{ r = '35;75;180'; c = '140;205;255' }
    $art = $script:Art
    if (-not $script:SupportsVT -or $Host.UI.RawUI.WindowSize.Width -le $art[0].Length + 2) {
        Write-Host "`n  TRACE FORENSICS" -ForegroundColor Blue
        Write-Host '  Made By @Roxii' -ForegroundColor Cyan
        return
    }
    Write-Host ''
    for ($y = 0; $y -lt $art.Count; $y += 2) {
        $line = '  '
        for ($x = 0; $x -lt $art[0].Length; $x++) {
            $t = [string]$art[$y][$x]; $b = [string]$art[$y + 1][$x]
            if ($t -eq '.' -and $b -eq '.') { $line += ' ' }
            elseif ($t -eq '.') { $line += "$e[38;2;$($rgb[$b])m$down$e[0m" }
            elseif ($b -eq '.') { $line += "$e[38;2;$($rgb[$t])m$up$e[0m" }
            elseif ($t -eq $b) { $line += "$e[38;2;$($rgb[$t])m$([char]0x2588)$e[0m" }
            else { $line += "$e[38;2;$($rgb[$t]);48;2;$($rgb[$b])m$up$e[0m" }
        }
        Write-Host $line
    }
    Write-Host "  $e[38;2;140;205;255mMade By @Roxii$e[0m"
}

function Show-Header {
    param([string]$Number, [string]$Title, [string]$Subtitle = '')
    $line = [string][char]0x2500
    Write-Host ''
    Write-Host "  $([char]0x250C)$line " -NoNewline -ForegroundColor DarkBlue
    Write-Host "$Number  $Title " -NoNewline -ForegroundColor Cyan
    Write-Host ($line * [Math]::Max(1, 66 - $Title.Length)) -ForegroundColor DarkBlue
    if ($Subtitle) { Write-Host "  $([char]0x2502) $Subtitle" -ForegroundColor DarkGray }
}

function Write-Field {
    param([string]$Label, [string]$Value, [string]$State = 'info', [string]$Detail = '')
    $color = switch ($State) { 'ok' { 'Green' } 'warn' { 'Yellow' } 'bad' { 'Red' } default { 'White' } }
    Write-Host "  $([char]0x2502) " -NoNewline -ForegroundColor DarkBlue
    Write-Host "$([char]0x25A0) " -NoNewline -ForegroundColor $color
    Write-Host ('{0,-18} = ' -f $Label) -NoNewline -ForegroundColor White
    Write-Host ('{0,-12} ' -f $Value) -NoNewline -ForegroundColor $color
    Write-Host $Detail -ForegroundColor DarkGray
}

function Add-Row {
    param([string]$Name, [string]$Value, [string]$Level, [string]$Detail = '')
    if ($Level -eq 'ok') { $script:Ok++ } elseif ($Level -eq 'warn') { $script:Warn += $Name } else { $script:Bad += $Name }
    $script:Findings += [pscustomobject]@{ Check = $Name; Value = $Value; Level = $Level; Detail = $Detail }
    Write-Field $Name $Value $Level $Detail
}

function Pause-Trace {
    Write-Host ''
    Write-Host '  Press any key to continue...' -ForegroundColor DarkGray
    try { $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { [void](Read-Host) }
}


function Test-Administrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-PropertyValue {
    param($Object, [string]$Name, $Default = $null)
    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) {
        $value = $Object.$Name
        if ($null -ne $value -and "$value" -ne '') { return $value }
    }
    return $Default
}

function Convert-Size {
    param([Int64]$Bytes)
    if ($Bytes -le 0) { return 'Unknown' }
    if ($Bytes -ge 1TB) { return ('{0:N2} TB' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    return ('{0:N2} KB' -f ($Bytes / 1KB))
}

function Get-VolumeKey {
    param($Volume)
    if ($Volume.DriveLetter) { return [string]$Volume.DriveLetter }
    if ($Volume.Path) { return [string]$Volume.Path }
    return [string]$Volume.UniqueId
}

function Get-EncryptionLabel {
    param($Volume)
    if ($Volume.IsLocked) { return 'BitLocker locked' }
    switch ($Volume.BitLockerStatus) {
        'FullyEncrypted'                { return 'BitLocker encrypted' }
        'FullyEncryptedWipeInProgress'  { return 'BitLocker encrypted' }
        'EncryptionInProgress'          { return 'BitLocker encrypting' }
        'EncryptionPaused'              { return 'BitLocker enc. paused' }
        'DecryptionInProgress'          { return 'BitLocker decrypting' }
        'DecryptionPaused'              { return 'BitLocker dec. paused' }
        'FullyDecrypted'                { return 'Not BitLocker encrypted' }
    }
    if ($Volume.FileSystem -in @('RAW','Unknown')) { return 'No readable filesystem' }
    return 'Not verified'
}


function Get-BitLockerInventory {
    $results = @{}
    $script:BitLockerError = $null
    if (-not (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)) {
        $script:BitLockerError = 'BitLocker module is not available on this system.'
        return $results
    }

    try {
        foreach ($bl in @(Get-BitLockerVolume -ErrorAction Stop)) {
            $key = ''
            if ($bl.MountPoint) { $key = ([string]$bl.MountPoint).TrimEnd('\').ToUpperInvariant() }
            if ($key) { $results[$key] = $bl }
        }
    } catch { $script:BitLockerError = $_.Exception.Message }
    return $results
}

function Get-ThirdPartyEncryptionHints {
    $hints = New-Object System.Collections.Generic.List[string]

    foreach ($processName in @('VeraCrypt','TrueCrypt')) {
        if (Get-Process -Name $processName -ErrorAction SilentlyContinue) {
            [void]$hints.Add("$processName process detected")
        }
    }

    foreach ($serviceName in @('veracrypt','truecrypt')) {
        $svc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
        if ($svc) { [void]$hints.Add("$serviceName service detected") }
    }

    return $hints.ToArray()
}

function Get-VolumeInventory {
    $bitlocker = Get-BitLockerInventory
    $thirdPartyHints = Get-ThirdPartyEncryptionHints
    $items = New-Object System.Collections.Generic.List[object]

    $volumes = @(Get-CimInstance -ClassName Win32_Volume -ErrorAction SilentlyContinue)
    foreach ($v in $volumes) {
        $drive = [string]$v.DriveLetter
        $path = [string]$v.Name
        $mountKey = $(if ($drive) { $drive } else { $path }).TrimEnd('\').ToUpperInvariant()
        $bl = $null
        if ($mountKey -and $bitlocker.ContainsKey($mountKey)) { $bl = $bitlocker[$mountKey] }

        $blStatus = 'Unavailable'
        $protection = 'Unknown'
        $lockStatus = 'Unknown'
        $percentage = $null
        $method = $null
        $protectors = @()

        if ($bl) {
            $blStatus = [string](Get-PropertyValue $bl 'VolumeStatus' 'Unknown')
            $protection = [string](Get-PropertyValue $bl 'ProtectionStatus' 'Unknown')
            $lockStatus = [string](Get-PropertyValue $bl 'LockStatus' 'Unknown')
            $percentage = Get-PropertyValue $bl 'EncryptionPercentage' $null
            $method = [string](Get-PropertyValue $bl 'EncryptionMethod' 'Unknown')
            $protectors = @($bl.KeyProtector | ForEach-Object {
                [pscustomobject]@{
                    Type = [string]$_.KeyProtectorType
                    Id = [string]$_.KeyProtectorId
                }
            })
        }

        $isLocked = ($lockStatus -eq 'Locked')
        $item = [pscustomobject]@{
            DriveLetter = $drive
            Path = $path
            UniqueId = [string]$v.DeviceID
            Label = [string]$v.Label
            FileSystem = [string](Get-PropertyValue $v 'FileSystem' 'Unknown')
            CapacityBytes = [Int64](Get-PropertyValue $v 'Capacity' 0)
            FreeBytes = [Int64](Get-PropertyValue $v 'FreeSpace' 0)
            BootVolume = [bool]$v.BootVolume
            SystemVolume = [bool]$v.SystemVolume
            BitLockerStatus = $blStatus
            ProtectionStatus = $protection
            LockStatus = $lockStatus
            IsLocked = $isLocked
            EncryptionPercentage = $percentage
            EncryptionMethod = $method
            KeyProtectors = $protectors
            ThirdPartyHints = $thirdPartyHints
            Assessment = ''
            Confidence = 'Low'
            Notes = @()
        }

        $assessment = Get-EncryptionLabel $item
        $item.Assessment = $assessment

        if ($bl) {
            $item.Confidence = 'High'
            if ($blStatus -eq 'FullyEncrypted' -or $blStatus -eq 'EncryptionInProgress') {
                $item.Notes += 'BitLocker state returned by Windows API.'
            } elseif ($blStatus -eq 'FullyDecrypted') {
                $item.Notes += 'Windows reports the volume as fully decrypted by BitLocker.'
            }
        } elseif ($item.FileSystem -in @('RAW','Unknown')) {
            $item.Confidence = 'Low'
            $item.Notes += 'An unreadable or RAW filesystem is not proof of encryption. Filesystem may be damaged, unsupported, or inaccessible.'
        } elseif ($isLocked) {
            $item.Confidence = 'Medium'
            $item.Notes += 'Volume reports locked state, but BitLocker status was not verified.'
        } else {
            $item.Notes += 'BitLocker state could not be queried. This does NOT mean the volume is unencrypted.'
        }

        [void]$items.Add($item)
    }

    return $items.ToArray()
}

function Update-Inventory {
    $script:Volumes = @(Get-VolumeInventory)
    $script:LastScan = Get-Date
}


function Get-DiskSnapshot {
    foreach ($d in @(Get-Disk -ErrorAction Stop)) {
        $id = "$($d.SerialNumber)".Trim()
        if (-not $id) { $id = "$($d.UniqueId)" }
        [pscustomobject]@{
            Id = $id
            Number = $d.Number
            Name = "$($d.FriendlyName)"
            Size = [Int64]$d.Size
            Style = "$($d.PartitionStyle)"
            Partitions = @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | ForEach-Object { '{0}:{1}' -f $_.Offset, $_.Size })
        }
    }
}

function Compare-DiskSnapshot {
    param($Old, $New)
    $now = (Get-Date).ToString('s')
    function Change($what, $disk, $detail) { [pscustomobject]@{ Time = $now; Change = $what; Disk = $disk; Detail = $detail } }
    function Part($key) { $o, $z = $key -split ':'; 'offset {0}, size {1}' -f (Convert-Size $o), (Convert-Size $z) }

    foreach ($d in @($New)) {
        $prev = @($Old) | Where-Object { $_.Id -eq $d.Id } | Select-Object -First 1
        if (-not $prev) { Change 'Disk added' $d.Name (Convert-Size $d.Size); continue }
        foreach ($k in @($d.Partitions)) { if ($k -and $k -notin @($prev.Partitions)) { Change 'Part. created' $d.Name (Part $k) } }
        foreach ($k in @($prev.Partitions)) { if ($k -and $k -notin @($d.Partitions)) { Change 'Part. removed' $d.Name (Part $k) } }
    }
    foreach ($d in @($Old)) {
        if ($d.Id -notin @($New | ForEach-Object { $_.Id })) { Change 'Disk removed' $d.Name (Convert-Size $d.Size) }
    }
}

function Get-DiskEvents {
    $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Partition/Diagnostic'; Id = 1006; StartTime = $script:Since } -ErrorAction Stop)
    $last = @{}
    foreach ($e in ($events | Sort-Object TimeCreated)) {
        $data = @{}
        foreach ($n in ([xml]$e.ToXml()).Event.EventData.Data) { $data[$n.Name] = $n.'#text' }
        $id = "$($data.SerialNumber)".Trim()
        if (-not $id) { $id = "$($data.Model)" }
        $size = [Int64]$data.Capacity
        $count = [int]$data.PartitionCount
        $prev = $last[$id]
        $what = $null
        if ($size -eq 0) { $what = 'Disk removed' }
        elseif (-not $prev -or $prev.Size -eq 0) { $what = 'Disk seen' }
        if ($prev -and $size -gt 0 -and $count -ne $prev.Count) {
            $what = if ($count -gt $prev.Count) { 'Part. created' } else { 'Part. removed' }
        }
        $keep = if ($size -eq 0 -and $prev) { $prev.Count } else { $count }
        $last[$id] = @{ Size = $size; Count = $keep }
        [pscustomobject]@{ Time = $e.TimeCreated.ToString('s'); Change = $what; Disk = "$($data.Model)"; Detail = "$count partition(s)"; Serial = $id; Bus = "$($data.BusType)"; Size = $size }
    }
}

function Show-DiskChanges {
    Show-Header '04' 'DISKS AND PARTITIONS'
    $script:DiskHistory = @(); $script:Disks = @()
    try {
        $script:Disks = @(Get-DiskSnapshot)
        $script:VolumeState = @(Get-CimInstance Win32_Volume -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Id = "$($_.DeviceID)"; Name = "$($_.DriveLetter) $($_.Label)".Trim(); Serial = "$($_.SerialNumber)"; FileSystem = "$($_.FileSystem)" }
        })
        foreach ($d in $script:Disks) {
            Write-Field "Disk $($d.Number)" $d.Style 'info' ('{0} | {1} | {2} partition(s)' -f $d.Name, (Convert-Size $d.Size), $d.Partitions.Count)
        }
        if (-not (Test-Path -LiteralPath $OutputDirectory)) { New-Item -ItemType Directory -Path $OutputDirectory -Force -ErrorAction Stop | Out-Null }
        $file = Join-Path $OutputDirectory "disks-$env:COMPUTERNAME.json"
        $hashFile = "$file.sha256"
        if (Test-Path -LiteralPath $file) {
            $current = (Get-FileHash -LiteralPath $file -Algorithm SHA256 -ErrorAction Stop).Hash
            $stored = "$(Get-Content -LiteralPath $hashFile -TotalCount 1)".Trim()
            if (-not $stored) { Add-Row 'Previous snapshot' 'No hash' 'warn' $current }
            elseif ($stored -eq $current) { Add-Row 'Previous snapshot' 'Verified' 'ok' "SHA256 $current" }
            else {
                Add-Row 'Previous snapshot' 'Altered' 'bad' "SHA256 does not match; a copy was kept"
                Copy-Item -LiteralPath $file -Destination "$file.altered-$(Get-Date -Format yyyyMMdd_HHmmss)" -ErrorAction Stop
            }
            $old = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $changes = @(Compare-DiskSnapshot $old.Disks $script:Disks)
            if ($old.Volumes) { $changes += @(Compare-VolumeSnapshot $old.Volumes $script:VolumeState) }
            foreach ($c in $changes) { Add-Timeline $c.Time 'Snapshot' "$($c.Change): $($c.Disk) ($($c.Detail))" }
            foreach ($c in $changes) { Add-Row $c.Change $c.Disk 'warn' "since last scan | $($c.Detail)" }
            if (-not $changes.Count) { Add-Row 'Since last scan' 'No change' 'ok' }
            $script:DiskHistory += $changes
        } else {
            Write-Field 'Baseline' 'Created' 'info' 'Changes will show from the next scan'
        }
        @{ Disks = $script:Disks; Volumes = $script:VolumeState } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8 -ErrorAction Stop
        $saved = (Get-FileHash -LiteralPath $file -Algorithm SHA256 -ErrorAction Stop).Hash
        Set-Content -LiteralPath $hashFile -Value $saved -Encoding ASCII -ErrorAction Stop
        Write-Field 'Snapshot saved' 'OK' 'ok' "SHA256 $saved"
        Write-Field 'Snapshot file' '' 'info' $file
    } catch { Add-Row 'Disk snapshot' 'Unverified' 'warn' $_.Exception.Message }

    try {
        $all = @(Get-DiskEvents)
        $script:UsbEvents = @($all | Where-Object { $_.Bus -eq '7' })
        $ev = @($all | Where-Object { $_.Change })
        foreach ($c in $ev) { Add-Timeline $c.Time 'Disk' "$($c.Change): $($c.Disk) ($($c.Detail))" }
        $script:DiskHistory += $ev
        foreach ($c in ($ev | Select-Object -Last 12)) {
            $level = if ($c.Change -like 'Part.*') { 'Yellow' } else { 'Gray' }
            Write-Host ('  {0} {1:dd/MM HH:mm}  {2,-14} {3} | {4}' -f [char]0x2502, [datetime]$c.Time, $c.Change, $c.Disk, $c.Detail) -ForegroundColor $level
        }
        $n = @($ev | Where-Object { $_.Change -like 'Part.*' }).Count
        if ($n) { Add-Row 'Event history' "$n changes" 'warn' 'Partition count changed since logon' }
        else { Add-Row 'Event history' 'No change' 'ok' 'Partition count, since logon' }
    } catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { Write-Field 'Event history' 'None' 'info' 'No 1006 events since logon' }
        else { Add-Row 'Event history' 'Unverified' 'warn' $_.Exception.Message }
    }
}


function Set-HistoryStart {
    if ($script:SinceOverride) { $script:Since = $script:SinceOverride; $script:SinceSource = 'set by operator'; return }
    $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    $script:Since = $boot; $script:SinceSource = 'boot time, logon not found'
    try {
        $user = ((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).UserName -split '\\')[-1]
        $times = foreach ($session in @(Get-CimInstance Win32_LogonSession -Filter 'LogonType=2 OR LogonType=10 OR LogonType=11' -ErrorAction Stop)) {
            $account = Get-CimAssociatedInstance -InputObject $session -ResultClassName Win32_Account -ErrorAction SilentlyContinue
            if ($account.Name -contains $user -and $session.StartTime -ge $boot) { $session.StartTime }
        }
        $first = $times | Sort-Object | Select-Object -First 1
        if ($first) { $script:Since = $first; $script:SinceSource = "logon of $user" }
    } catch {}
}

function Add-Timeline($time, $source, $text) {
    $script:Timeline += [pscustomobject]@{ Time = ([datetime]$time).ToString('yyyy-MM-dd HH:mm:ss'); Source = $source; Event = $text }
}

function Compare-VolumeSnapshot($Old, $New) {
    foreach ($v in @($New)) {
        $prev = @($Old) | Where-Object { $_.Id -eq $v.Id } | Select-Object -First 1
        if (-not $prev) { continue }
        $what = $null
        if ($prev.Serial -ne $v.Serial) { $what = 'Formatted' }
        elseif ($prev.FileSystem -ne $v.FileSystem) { $what = 'FS changed' }
        if ($what) { [pscustomobject]@{ Time = (Get-Date).ToString('s'); Change = $what; Disk = $v.Name; Detail = "$($prev.FileSystem) $($prev.Serial) -> $($v.FileSystem) $($v.Serial)" } }
    }
}

function Show-VeraCryptTraces {
    Show-Header '03' 'VERACRYPT / TRUECRYPT'
    foreach ($tool in 'VeraCrypt','TrueCrypt') {
        $traces = @()
        if (Get-Process -Name $tool) { $traces += 'running' }
        if (Get-Service -Name $tool) { $traces += 'driver service' }
        if (Test-Path "$env:ProgramFiles\$tool\$tool.exe") { $traces += 'installed' }
        foreach ($pf in @(Get-ChildItem "$env:SystemRoot\Prefetch\$tool*.pf" -Force)) {
            $traces += 'Prefetch {0:dd/MM HH:mm}' -f $pf.LastWriteTime
            if ($pf.LastWriteTime -ge $script:Since) { Add-Timeline $pf.LastWriteTime 'Prefetch' "$($pf.Name) updated (execution)" }
        }
        $mounted = Get-ItemProperty 'HKLM:\SYSTEM\MountedDevices'
        foreach ($prop in @($mounted.PSObject.Properties)) {
            if ($prop.Value -is [byte[]] -and [Text.Encoding]::Unicode.GetString($prop.Value) -match $tool) { $traces += "mount record $($prop.Name)" }
        }
        if ($traces) { Add-Row $tool 'Traces' 'warn' ($traces -join '; ') } else { Add-Row $tool 'No traces' 'ok' }
    }
}

function Show-UsbHistory {
    Show-Header '05' 'USB HISTORY (since logon)'
    $groups = @($script:UsbEvents | Group-Object Serial)
    foreach ($g in $groups) {
        $items = @($g.Group | Sort-Object Time)
        $state = if ($items[-1].Size -eq 0) { 'Removed' } else { 'Connected' }
        Write-Field $items[0].Disk $state 'info' ('S/N {0} | first {1:HH:mm} | last {2:HH:mm}' -f $g.Name, [datetime]$items[0].Time, [datetime]$items[-1].Time)
    }
    if (-not $groups.Count) { Write-Field 'USB storage' 'None' 'info' 'No USB disk events read since logon' }
    $known = @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\USBSTOR' | Get-ChildItem)
    Write-Field 'Registered ever' "$($known.Count)" 'info' 'USBSTOR entries, any date'
}

function Export-HtmlReport($Path) {
    function Table($title, $rows, $cols) {
        $enc = { param($x) [Net.WebUtility]::HtmlEncode("$x") }
        $head = ($cols | ForEach-Object { "<th>$_</th>" }) -join ''
        $body = foreach ($r in @($rows)) {
            '<tr class="' + (& $enc $r.Level) + '">' + (($cols | ForEach-Object { '<td>' + (& $enc $r.$_) + '</td>' }) -join '') + '</tr>'
        }
        "<h2>$title</h2><table><tr>$head</tr>$($body -join '')</table>"
    }
    $info = [pscustomobject]@{ Case = $script:Case; Operator = $script:OperatorName; Computer = $env:COMPUTERNAME; User = $env:USERNAME
        Generated = (Get-Date).ToString('s'); Since = "$($script:Since.ToString('s')) ($($script:SinceSource))" }
    $html = @(
        '<!doctype html><meta charset="utf-8"><title>Trace Forensics Report</title>'
        '<style>body{font:14px Segoe UI,sans-serif;margin:32px;color:#111}h1,h2{color:#234bb4}table{border-collapse:collapse;width:100%}th,td{border:1px solid #ccd;padding:4px 8px;text-align:left;word-break:break-word}.warn{background:#fff5cc}.bad{background:#ffdada}</style>'
        '<h1>Trace Forensics</h1>'
        (Table 'Case' $info @('Case','Operator','Computer','User','Generated','Since'))
        (Table 'Findings' $script:Findings @('Check','Value','Level','Detail'))
        (Table 'Volumes' $script:Volumes @('DriveLetter','Label','FileSystem','Assessment','CapacityBytes'))
        (Table 'Disks' $script:Disks @('Number','Name','Id','Style','Size'))
        (Table 'Timeline' $script:Timeline @('Time','Source','Event'))
        '<p>Live collection, not a forensic image. An empty section is not proof that nothing happened.</p>'
    )
    $html | Set-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction Stop
}

function Get-SystemPartitions {
    $types = @{ '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' = 'EFI system'
                '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' = 'Microsoft reserved'
                '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}' = 'Windows recovery' }
    $map = @{}
    foreach ($part in @(Get-Partition -ErrorAction SilentlyContinue)) {
        $kind = if ($part.GptType) { $types["$($part.GptType)".ToLower()] }
        if (-not $kind -and $part.MbrType -eq 39) { $kind = 'Windows recovery' }
        if (-not $kind -and $part.IsSystem) { $kind = 'System partition' }
        if ($kind) { foreach ($path in @($part.AccessPaths)) { if ($path) { $map[$path] = $kind } } }
    }
    return $map
}

function Invoke-VolumeScan {
    $script:Ok = 0; $script:Warn = @(); $script:Bad = @()
    $script:Findings = @(); $script:Timeline = @(); $script:UsbEvents = @()
    Set-HistoryStart
    Write-Host "`n  History since $($script:Since.ToString('dd/MM HH:mm:ss')) ($($script:SinceSource))" -ForegroundColor DarkGray

    Show-Header '01' 'VOLUMES'
    $system = Get-SystemPartitions
    $i = 0
    foreach ($v in $script:Volumes) {
        $i++
        $name = if ($v.DriveLetter) { $v.DriveLetter } else { "Volume $i" }
        $value = 'Unverified'; $level = 'warn'
        if ($v.IsLocked) { $value = 'Locked'; $level = 'bad' }
        else {
            switch -Wildcard ($v.BitLockerStatus) {
                'FullyDecrypted'   { $value = 'Clear'; $level = 'ok' }
                'FullyEncrypted*'  { $value = 'Encrypted' }
                '*InProgress'      { $value = 'In progress' }
                '*Paused'          { $value = 'Paused' }
            }
        }
        $detail = '{0} | {1} | {2}' -f $v.FileSystem, (Convert-Size $v.CapacityBytes), $v.Label
        $kind = $system[$v.UniqueId]
        if (-not $kind -and $v.SystemVolume) { $kind = 'System partition' }
        if ($kind -and $value -eq 'Unverified') { $value = 'System'; $level = 'ok'; $detail += " | $kind" }
        Add-Row $name $value $level $detail
    }
    if (-not $script:Volumes.Count) { Add-Row 'Volumes' 'None' 'bad' 'Windows returned no volumes' }

    Show-Header '02' 'BITLOCKER'
    if ($script:BitLockerError) { Add-Row 'BitLocker query' 'Failed' 'bad' $script:BitLockerError }
    $active = @($script:Volumes | Where-Object { $_.IsLocked -or $_.BitLockerStatus -notin @('FullyDecrypted','Unavailable','Unknown') })
    foreach ($v in $active) {
        $name = if ($v.DriveLetter) { $v.DriveLetter } else { '[No letter]' }
        if ($v.IsLocked) { Write-Field $name 'Locked' 'bad' 'Details available after unlock'; continue }
        $types = @($v.KeyProtectors | ForEach-Object { $_.Type }) -join ', '
        Write-Field $name "$($v.ProtectionStatus)" 'info' ('{0} | {1}% | {2}' -f $v.EncryptionMethod, $v.EncryptionPercentage, $types)
    }
    if (-not $active.Count -and -not $script:BitLockerError) { Write-Field 'Encrypted volumes' 'None' 'ok' 'Among the volumes BitLocker reported' }

    Show-VeraCryptTraces

    Show-DiskChanges
    Show-UsbHistory
    $script:Timeline = @($script:Timeline | Sort-Object Time)

    Show-Header '06' 'SUMMARY'
    Write-Host ("  {0} OK   " -f $script:Ok) -NoNewline -ForegroundColor Green
    Write-Host ("{0} WARNINGS   " -f $script:Warn.Count) -NoNewline -ForegroundColor Yellow
    Write-Host ("{0} ALERTS" -f $script:Bad.Count) -ForegroundColor Red
    if ($script:Bad) { Write-Host "  Alerts   : $($script:Bad -join ', ')" -ForegroundColor Red }
    if ($script:Warn) { Write-Host "  Review   : $($script:Warn -join ', ')" -ForegroundColor Yellow }
    if (-not $script:Bad -and -not $script:Warn) { Write-Host '  Nothing flagged by these checks' -ForegroundColor Green }
    Write-Host ''
}

function Show-VolumeDetails {
    if (-not $script:Volumes.Count) { Update-Inventory }
    Show-Header '02' 'VOLUME DETAILS' 'Select a discovered volume to inspect its metadata.'
    for ($i = 0; $i -lt $script:Volumes.Count; $i++) {
        $v = $script:Volumes[$i]
        $name = if ($v.DriveLetter) { $v.DriveLetter } else { '[No drive letter]' }
        Write-Host ('  [{0}] {1,-18} {2}' -f ($i + 1), $name, $v.Assessment) -ForegroundColor White
    }
    Write-Host '  [Q] Back' -ForegroundColor DarkGray
    $choice = Read-Host "`n  Select volume"
    if ($choice -notmatch '^\d+$') { return }
    $n = [int]$choice - 1
    if ($n -lt 0 -or $n -ge $script:Volumes.Count) { return }

    $v = $script:Volumes[$n]
    Show-Header '02' 'VOLUME DETAILS' (Get-VolumeKey $v)
    Write-Field 'Assessment' $v.Assessment 'info'
    Write-Field 'Confidence' $v.Confidence 'info'
    Write-Field 'Volume label' $(if ($v.Label) { $v.Label } else { '(none)' }) 'info'
    Write-Field 'Filesystem' $v.FileSystem 'info'
    Write-Field 'Capacity' (Convert-Size $v.CapacityBytes) 'info'
    Write-Field 'Free space' (Convert-Size $v.FreeBytes) 'info'
    Write-Field 'BitLocker status' $v.BitLockerStatus 'info'
    Write-Field 'Protection' $v.ProtectionStatus 'info'
    Write-Field 'Lock status' $v.LockStatus 'info'
    Write-Field 'Encryption method' $v.EncryptionMethod 'info'
    Write-Field 'Encryption %' $(if ($null -ne $v.EncryptionPercentage) { "$($v.EncryptionPercentage)%" } else { 'Unknown' }) 'info'
    Write-Field 'Boot volume' "$($v.BootVolume)" 'info'
    Write-Field 'System volume' "$($v.SystemVolume)" 'info'

    Write-Host ''
    Write-Host '  KEY PROTECTORS (identifiers only; no secrets)' -ForegroundColor Cyan
    if ($v.KeyProtectors.Count) {
        foreach ($kp in $v.KeyProtectors) {
            Write-Host "  • $($kp.Type)  $($kp.Id)" -ForegroundColor Gray
        }
    } else {
        Write-Host '  No protector metadata returned.' -ForegroundColor DarkGray
    }
    if ($v.Notes.Count) {
        Write-Host ''
        Write-Host '  NOTES' -ForegroundColor Cyan
        foreach ($note in $v.Notes) { Write-Host "  • $note" -ForegroundColor DarkGray }
    }
    Pause-Trace
}


function Get-BitLockerVolumeForTarget {
    param($Volume)
    if (-not (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)) { return $null }
    if (-not $Volume.DriveLetter) { return $null }
    try {
        return Get-BitLockerVolume -MountPoint $Volume.DriveLetter -ErrorAction Stop
    } catch { return $null }
}

function Invoke-AuthorizedUnlock {
    if (-not (Test-Administrator)) {
        Write-Host '  Administrator privileges are required for this operation.' -ForegroundColor Yellow
        return
    }
    Update-Inventory

    Show-Header '03' 'AUTHORIZED BITLOCKER UNLOCK' 'This action changes the volume access state. It does not permanently decrypt it.'
    $lockedVolumes = @($script:Volumes | Where-Object { $_.IsLocked -or $_.LockStatus -eq 'Locked' })
    if (-not $lockedVolumes.Count) {
        Write-Host '  No candidate BitLocker volumes were found in the current inventory.' -ForegroundColor Yellow
        Write-Host '  Refresh the scan if a drive was connected recently.' -ForegroundColor DarkGray
        return
    }

    for ($i = 0; $i -lt $lockedVolumes.Count; $i++) {
        $v = $lockedVolumes[$i]
        $label = if ($v.DriveLetter) { $v.DriveLetter } else { '[No drive letter]' }
        Write-Host ('  [{0}] {1,-18} {2,-24} {3}' -f ($i + 1), $label, $v.LockStatus, $v.BitLockerStatus) -ForegroundColor White
    }
    Write-Host '  [Q] Cancel' -ForegroundColor DarkGray
    $choice = Read-Host "`n  Select target volume"
    if ($choice -notmatch '^\d+$') { return }
    $n = [int]$choice - 1
    if ($n -lt 0 -or $n -ge $lockedVolumes.Count) { return }

    $target = $lockedVolumes[$n]
    if (-not $target.DriveLetter) {
        Write-Host '  This volume has no drive letter. This build will not guess a mount target.' -ForegroundColor Yellow
        return
    }

    Write-Host ''
    Write-Host "  Target: $($target.DriveLetter)" -ForegroundColor White
    Write-Host '  SAFETY: Unlocking is not a write-protection mechanism. Windows may update filesystem metadata after access.' -ForegroundColor Yellow
    Write-Host '  For strict evidence preservation, acquire a forensic image using a write blocker first.' -ForegroundColor Yellow
    $confirm = Read-Host '  Type UNLOCK to continue'
    if ($confirm -cne 'UNLOCK') {
        Write-Host '  Operation cancelled.' -ForegroundColor DarkGray
        return
    }

    $bl = Get-BitLockerVolumeForTarget $target
    if (-not $bl) {
        Write-Host '  BitLocker metadata could not be queried for this target. No unlock attempted.' -ForegroundColor Red
        return
    }

    $method = Read-Host "`n  Credential method: [1] Recovery password  [2] Password protector  [Q] Cancel"
    try {
        if ($method -eq '1') {
            $secure = Read-Host '  Enter the 48-digit recovery password' -AsSecureString
            $plain = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
            try {
                $recovery = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($plain)
                if ($recovery -notmatch '^\d{6}(-\d{6}){7}$') {
                    Write-Host '  Invalid format. Expected eight groups of six digits.' -ForegroundColor Red
                    return
                }
                Unlock-BitLocker -MountPoint $target.DriveLetter -RecoveryPassword $recovery -ErrorAction Stop | Out-Null
            } finally {
                if ($plain -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($plain) }
                $recovery = $null
                $secure = $null
            }
        } elseif ($method -eq '2') {
            $secure = Read-Host '  Enter the BitLocker password' -AsSecureString
            Unlock-BitLocker -MountPoint $target.DriveLetter -Password $secure -ErrorAction Stop | Out-Null
            $secure = $null
        } else {
            Write-Host '  Operation cancelled.' -ForegroundColor DarkGray
            return
        }

        Start-Sleep -Milliseconds 900
        $verify = Get-BitLockerVolumeForTarget $target
        if ($verify -and [string]$verify.LockStatus -eq 'Unlocked') {
            Write-Host '  Volume successfully unlocked.' -ForegroundColor Green
            Write-Host '  The volume remains encrypted; it is only accessible while unlocked.' -ForegroundColor DarkGray
            Add-ReportEvent 'AuthorizedUnlock' ([pscustomobject]@{
                Target = $target.DriveLetter
                Result = 'Unlocked'
                Timestamp = (Get-Date).ToString('o')
                CredentialType = if ($method -eq '1') { 'RecoveryPassword' } else { 'PasswordProtector' }
                SecretRecorded = $false
            })
        } else {
            Write-Host '  Unlock command returned, but the unlocked state could not be verified.' -ForegroundColor Yellow
        }
        Update-Inventory
    } catch {
        Write-Host "  Unlock failed: $($_.Exception.Message)" -ForegroundColor Red
        Add-ReportEvent 'AuthorizedUnlock' ([pscustomobject]@{
            Target = $target.DriveLetter
            Result = 'Failed'
            Error = $_.Exception.Message
            SecretRecorded = $false
        })
    }
}


function Add-ReportEvent {
    param([string]$Type, $Data)
    $script:Reports += [pscustomobject]@{
        Type = $Type
        Timestamp = (Get-Date).ToString('o')
        Data = $Data
    }
}

function New-ForensicReport {
    if (-not $script:Volumes.Count) { Update-Inventory }
    try {
        if (-not (Test-Path -LiteralPath $OutputDirectory)) {
            New-Item -ItemType Directory -Path $OutputDirectory -Force -ErrorAction Stop | Out-Null
        }
    } catch {
        Write-Host "  Cannot create report folder: $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $base = Join-Path $OutputDirectory "TraceForensics_$stamp"
    $script:Case = if ($CaseNumber) { $CaseNumber } elseif ($AutoScan) { 'Not provided' } else { Read-Host '  Case number' }
    $script:OperatorName = if ($Operator) { $Operator } elseif ($AutoScan) { 'Not provided' } else { Read-Host '  Operator name' }
    $os = Get-CimInstance Win32_OperatingSystem

    $report = [pscustomobject]@{
        Tool = $script:App
        CaseNumber = $script:Case
        Operator = $script:OperatorName
        HistorySince = "$($script:Since.ToString('o')) ($($script:SinceSource))"
        Findings = @($script:Findings)
        Timeline = @($script:Timeline)
        Version = $script:Version
        GeneratedAt = (Get-Date).ToString('o')
        ComputerName = $env:COMPUTERNAME
        UserName = $env:USERNAME
        OperatingSystem = [string]$os.Caption
        PowerShellVersion = $PSVersionTable.PSVersion.ToString()
        Administrator = (Test-Administrator)
        CollectionMode = 'Live system; read-only inventory except separately authorized unlock actions'
        LastScan = if ($script:LastScan) { $script:LastScan.ToString('o') } else { $null }
        Volumes = @($script:Volumes)
        Actions = @($script:Reports)
        Disks = @($script:Disks)
        DiskHistory = @($script:DiskHistory)
        Limitations = @(
            'A live Windows collection is not equivalent to a forensic disk image.',
            'RAW filesystem status is not proof of encryption.',
            'Third-party encryption hints are indicators only, not confirmation.',
            'Unlocking changes access state and may permit Windows to write metadata.'
        )
    }

    $jsonPath = "$base.json"
    $csvPath = "$base.csv"
    try {
        $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $jsonPath -Encoding UTF8 -ErrorAction Stop

    $csvRows = foreach ($v in $script:Volumes) {
        [pscustomobject]@{
            DriveLetter = $v.DriveLetter
            Path = $v.Path
            Label = $v.Label
            FileSystem = $v.FileSystem
            CapacityBytes = $v.CapacityBytes
            FreeBytes = $v.FreeBytes
            Assessment = $v.Assessment
            Confidence = $v.Confidence
            BitLockerStatus = $v.BitLockerStatus
            ProtectionStatus = $v.ProtectionStatus
            LockStatus = $v.LockStatus
            EncryptionMethod = $v.EncryptionMethod
            EncryptionPercentage = $v.EncryptionPercentage
            BootVolume = $v.BootVolume
            SystemVolume = $v.SystemVolume
        }
    }
        $csvRows | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
        Export-HtmlReport "$base.html"
        $hashes = foreach ($file in @($jsonPath, $csvPath, "$base.html")) {
            '{0}  {1}' -f (Get-FileHash -LiteralPath $file -Algorithm SHA256 -ErrorAction Stop).Hash, (Split-Path $file -Leaf)
        }
        $hashes | Set-Content -LiteralPath "$base.sha256" -Encoding ASCII -ErrorAction Stop
    } catch {
        Write-Host "  Report failed: $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    Write-Host ''
    Write-Host '  REPORT GENERATED' -ForegroundColor Green
    Write-Field 'JSON' $jsonPath 'ok'
    Write-Field 'CSV' $csvPath 'ok'
    Write-Field 'HTML' "$base.html" 'ok'
    Write-Field 'SHA256' "$base.sha256" 'ok'
    Write-Host '  Reports contain metadata only. Credential secrets are never intentionally written.' -ForegroundColor DarkGray
}


function Show-Report {
    if (-not $NoBanner) { Show-Banner }
    $os = Get-CimInstance Win32_OperatingSystem
    $boot = $os.LastBootUpTime
    $up = (Get-Date) - $boot
    Write-Host ("`n  {0} | {1}\{2} | Boot {3:dd/MM HH:mm} | Uptime {4}d {5}h {6}m" -f $os.Caption, $env:COMPUTERNAME, $env:USERNAME, $boot, $up.Days, $up.Hours, $up.Minutes) -ForegroundColor DarkGray
    Invoke-VolumeScan
}

function Start-TraceForensics {
    Initialize-Console
    if (-not (Test-Administrator)) { Write-Host "`n  Run as Administrator" -ForegroundColor Yellow; return }
    Update-Inventory

    while ($true) {
        Show-Report
        if ($AutoScan) { New-ForensicReport; return }
        Write-Host '  [D] Details   [U] Unlock   [R] Report   [S] Rescan   [Q] Quit' -ForegroundColor Cyan
        $choice = Read-Host '  TRACE'
        switch (([string]$choice).Trim()) {
            'D' { Show-VolumeDetails }
            'U' { Invoke-AuthorizedUnlock; Pause-Trace }
            'R' { New-ForensicReport; Pause-Trace }
            'S' { Update-Inventory }
            'Q' { return }
        }
    }
}

Start-TraceForensics
