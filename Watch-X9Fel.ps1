# Read-only Windows USB presence check. Does not open the device or start a flasher.
param([ValidateRange(1,3600)][int]$Seconds = 60)
$ErrorActionPreference = 'Stop'
$timer = [Diagnostics.Stopwatch]::StartNew()
$last = ''
$drops = 0
$samples = 0
$start = $null
$longest = 0
do {
    $devices = & pnputil.exe /enum-devices /connected
    if ($LASTEXITCODE -ne 0) { throw "PnP enumeration failed ($LASTEXITCODE)" }
    $present = [bool]($devices -match 'USB\x5cVID_1F3A&PID_EFE8\x5c')
    $now = $timer.Elapsed.TotalSeconds
    $samples++
    if ($present) {
        if ($null -eq $start) { $start = $now }
        $longest = [Math]::Max($longest, ($now - $start))
        $state = 'Present'
    } else {
        if ($null -ne $start) { $drops++ }
        $start = $null
        $state = 'Absent'
    }
    if ($state -ne $last) {
        '{0:HH:mm:ss.fff}  FEL {1}' -f (Get-Date), $state
        $last = $state
    }
    Start-Sleep -Milliseconds 300
} while ($timer.Elapsed.TotalSeconds -lt $Seconds)
'Samples {0} | Observed drops {1} | Longest observed presence {2:N1} s' -f $samples,$drops,$longest
'Short interruptions between samples can be missed. USB presence alone does not verify flashing.'
