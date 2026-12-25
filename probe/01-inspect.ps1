<#
Step 1: READ-ONLY inspection. Installs nothing, changes nothing, records nothing, sends nothing.
  powershell -ExecutionPolicy Bypass -File .\01-inspect.ps1            before a call
  powershell -ExecutionPolicy Bypass -File .\01-inspect.ps1 -Watch     start it, then make the call
#>
[CmdletBinding()]
param([switch] $Watch, [ValidateRange(10, 300)] [int] $Seconds = 90)

. (Join-Path $PSScriptRoot 'common.ps1')
Initialize-Probe
$report = Start-Report ('report-01-{0}.txt' -f $(if ($Watch) { 'watch' } else { 'inspect' }))

function Format-Endpoint($e) {
    $level = if ($e.Volume -ge 0) { '{0,3:P0}' -f $e.Volume } else { '-' }
    $mute = if ($e.Muted) { ' MUTED' } else { '' }
    $problem = if ($e.Problem) { "  [$($e.Problem)]" } else { '' }
    '{0,-9} {1,-10} {2}  vol {3}{4}  {5}{6}' -f $e.Flow, $e.State, (Hide-Private $e.Name), $level, $mute, $e.Format, $problem
}

try {
    if (-not $Watch) {
        Write-Host '=== System ==='
        $os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        Write-Host ("Windows build  : {0}.{1} ({2}), {3}" -f $os.CurrentBuild, $os.UBR, $os.DisplayVersion, $env:PROCESSOR_ARCHITECTURE)
        $link = Get-AppxPackage Microsoft.YourPhone -ErrorAction SilentlyContinue
        Write-Host ("Phone Link     : {0}" -f $(if ($link) { $link.Version } else { 'not installed' }))
        $api = 'unknown'
        try {
            $null = [Windows.Foundation.Metadata.ApiInformation, Windows.Foundation.Metadata, ContentType = WindowsRuntime]
            $api = [Windows.Foundation.Metadata.ApiInformation]::IsApiContractPresent('Windows.ApplicationModel.Calls.CallsPhoneContract', 6)
        } catch { $api = "unknown ($($_.Exception.Message))" }
        Write-Host "Call control API (CallsPhoneContract v6): $api"
    
        Write-Host "`n=== Bluetooth radio ==="
        $radios = @(Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match '^(USB|PCI|ACPI|UART)' })
        if (-not $radios) { Write-Host 'No Bluetooth radio found.' }
        foreach ($r in $radios) {
            Write-Host ("{0} | status {1} | driver {2}" -f (Hide-Private $r.FriendlyName), $r.Status, (Get-DeviceProperty $r.InstanceId 'DEVPKEY_Device_DriverVersion'))
            Write-Host ("    chip id: {0}" -f @(Get-DeviceProperty $r.InstanceId 'DEVPKEY_Device_HardwareIds')[0])
        }
        $hfp = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Bluetooth\Audio\Hfp\HandsFree' -ErrorAction SilentlyContinue
        Write-Host ("Hands-free role: {0}" -f $(if ($hfp) { "Enabled=$($hfp.Enabled) ProfileVersion=$($hfp.ProfileVersion)" } else { 'no registry entry' }))
        $gateways = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'BTHENUM\{0000111f-*' })
        Write-Host ("Paired phones offering call audio: {0}" -f $gateways.Count)
        foreach ($g in $gateways) {
            Write-Host ("    {0} | status {1} | connected {2}" -f (Hide-Private $g.FriendlyName), $g.Status, (Get-DeviceProperty $g.InstanceId 'DEVPKEY_Device_IsConnected'))
        }

        Write-Host "`n=== Audio devices ==="
        $defaults = @{}
        foreach ($d in @(@(0, 0, 'default playback'), @(0, 2, 'default COMMUNICATIONS playback'), @(1, 0, 'default recording'), @(1, 2, 'default COMMUNICATIONS recording'))) {
            $id = [CallProbe.Devices]::DefaultId($d[0], $d[1])
            if ($id) { $defaults[$id] = @($defaults[$id]) + $d[2] | Where-Object { $_ } }
        }
        $listed = [CallProbe.Devices]::ListIds()
        foreach ($id in $listed) {
            $e = [CallProbe.Devices]::Describe($id)
            if ($e.State -eq 'NotPresent') { continue }
            Write-Host (Format-Endpoint $e)
            if ($defaults[$id]) { Write-Host ("            ^ " + ($defaults[$id] -join ', ')) -ForegroundColor Cyan }
        }
    
        Write-Host "`n=== Phone-call audio endpoints ==="
        $call = Get-CallEndpointIds
        if (-not $call) { Write-Host 'None right now. Normal outside a call; run again with -Watch.' }
        foreach ($id in $call) {
            $hidden = if ($listed -contains $id) { 'listed normally' } else { 'HIDDEN from the normal device list' }
            Write-Host ("{0}  <- {1}" -f (Format-Endpoint ([CallProbe.Devices]::Describe($id))), $hidden) -ForegroundColor Green
        }
        Write-Host "`nNothing was changed. No call was made, so the two call endpoints are not expected yet."
        Write-Host "Next: place the call, answer it on the PC, then run this again with  -Watch"
        return
    }
    
    Write-Host "Watching for $Seconds seconds. Make the call now and answer it in Phone Link. Ctrl+C stops."
    $watchStart = Get-Date
    $last = @{}; $maxPeak = @{}; $everActive = @{}; $labels = @{}; $nextScan = $watchStart; $call = @()
    while (((Get-Date) - $watchStart).TotalSeconds -lt $Seconds) {
        if ((Get-Date) -ge $nextScan) { $call = Get-CallEndpointIds; $nextScan = (Get-Date).AddSeconds(2) }
        $targets = [ordered]@{}
        foreach ($id in $call) { $targets[$id] = 'PHONE CALL endpoint' }
        foreach ($flow in 0, 1) {
            $id = [CallProbe.Devices]::DefaultId($flow, 2)
            if ($id -and -not $targets.Contains($id)) { $targets[$id] = 'Default communications' }
        }
        foreach ($id in $targets.Keys) {
            $e = [CallProbe.Devices]::Describe($id)
            $key = "$($targets[$id]) / $($e.Flow)"
            if ($e.State -eq 'Active') { $everActive[$key] = $true }
            if ($e.Peak -gt [double]$maxPeak[$key]) { $maxPeak[$key] = $e.Peak }
            $users = @($e.ActiveSessionPids | ForEach-Object {
                if (-not $labels.ContainsKey($_)) { $labels[$_] = Get-ProcessLabel $_ }
                $labels[$_]
            }) -join ', '
            $signature = "$id|$($e.State)|$($e.Muted)|$users|$($e.Format)"
            if ($last[$key] -ne $signature) {
                $last[$key] = $signature
                Write-Host ("{0:HH:mm:ss}  {1}: {2}" -f (Get-Date), $targets[$id], (Format-Endpoint $e))
                if ($users) { Write-Host "          in use by: $users" -ForegroundColor Cyan }
            }
        }
        Start-Sleep -Milliseconds 250
    }
    Write-Host "`n=== Summary ==="
    foreach ($key in @('PHONE CALL endpoint / Playback', 'PHONE CALL endpoint / Recording', 'Default communications / Playback', 'Default communications / Recording')) {
        Write-Host ("{0,-36} active: {1,-5}  highest level: {2:P1}" -f $key, [bool]$everActive[$key], [double]$maxPeak[$key])
    }
    if ($everActive['PHONE CALL endpoint / Playback'] -and $everActive['PHONE CALL endpoint / Recording']) {
        Write-Host 'RESULT: PATH A IS AVAILABLE. Windows gave this PC its own call audio endpoints.' -ForegroundColor Green
        Write-Host 'It does NOT yet prove audio passes through them. That is what 02-call-test.ps1 measures.'
    } elseif ($everActive['Default communications / Playback'] -or $everActive['Default communications / Recording']) {
        Write-Host 'RESULT: PATH A IS NOT AVAILABLE on this PC.' -ForegroundColor Yellow
        Write-Host 'Windows carried the call on the ordinary default communications devices, so there is no'
        Write-Host 'separate place for a program to write into. Do NOT run 02-call-test.ps1. The next step'
        Write-Host 'needs a virtual audio cable, which means installing a driver, and that needs your approval.'
    } else {
        Write-Host 'RESULT: NO CALL AUDIO SEEN AT ALL. The call probably never moved to this PC.' -ForegroundColor Red
        Write-Host 'In the Phone Link call window, switch the audio to this PC, then run this again.'
    }

}
finally { Stop-Report $report }
