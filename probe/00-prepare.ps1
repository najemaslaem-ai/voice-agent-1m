<#
Step 0: readiness check for the whole experiment, then opens Phone Link.
Reads settings only. Installs nothing, changes no setting, records no audio.
  powershell -ExecutionPolicy Bypass -File .\00-prepare.ps1
  powershell -ExecutionPolicy Bypass -File .\00-prepare.ps1 -NoLaunch
#>
[CmdletBinding()]
param([switch] $NoLaunch)

. (Join-Path $PSScriptRoot 'common.ps1')
Initialize-Probe
$report = Start-Report 'report-00-prepare.txt'
$script:blockers = 0

function Say([bool] $Ok, [string] $Item, [string] $Detail) {
    if (-not $Ok) { $script:blockers++ }
    Write-Host ("[{0}] {1,-24} {2}" -f $(if ($Ok) { ' OK ' } else { 'STOP' }), $Item, $Detail) -ForegroundColor $(if ($Ok) { 'Green' } else { 'Red' })
}
function Note([string] $Item, [string] $Detail) {
    Write-Host ("[note] {0,-24} {1}" -f $Item, $Detail)
}

try {
    Write-Host '=== Readiness ==='
    $os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $build = [int] $os.CurrentBuild
    Say ($build -ge 18362) 'Windows version' ("build {0}.{1} ({2}), {3}" -f $build, $os.UBR, $os.DisplayVersion, $env:PROCESSOR_ARCHITECTURE)
    Note 'Per-app audio capture' $(if ($build -ge 20348) { 'available (spare path, needs build 20348+)' } else { 'not on this build; the spare path is unavailable' })

    $api = 'no'
    try {
        $null = [Windows.Foundation.Metadata.ApiInformation, Windows.Foundation.Metadata, ContentType = WindowsRuntime]
        if ([Windows.Foundation.Metadata.ApiInformation]::IsApiContractPresent('Windows.ApplicationModel.Calls.CallsPhoneContract', 6)) { $api = 'yes' }
    } catch { $api = "could not ask ($($_.Exception.Message))" }
    Note 'Call-control API' "$api  (decides whether answering can ever be automatic on Windows)"

    $radios = @(Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match '^(USB|PCI|ACPI|UART)' })
    Say ($radios.Count -gt 0) 'Bluetooth radio' ("{0} found" -f $radios.Count)
    foreach ($r in $radios) {
        Note '  radio' ("{0} | status {1} | driver {2} | chip {3}" -f (Hide-Private $r.FriendlyName), $r.Status, (Get-DeviceProperty $r.InstanceId 'DEVPKEY_Device_DriverVersion'), @(Get-DeviceProperty $r.InstanceId 'DEVPKEY_Device_HardwareIds')[0])
    }
    $service = Get-Service bthserv -ErrorAction SilentlyContinue
    Say ($service -and $service.Status -eq 'Running') 'Bluetooth service' $(if ($service) { "$($service.Status)" } else { 'not installed' })

    $hfp = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Bluetooth\Audio\Hfp\HandsFree' -ErrorAction SilentlyContinue
    Note 'Hands-free role' $(if ($hfp) { "Enabled=$($hfp.Enabled) ProfileVersion=$($hfp.ProfileVersion)" } else { 'no registry entry' })

    $link = Get-AppxPackage Microsoft.YourPhone -ErrorAction SilentlyContinue
    Say ([bool] $link) 'Phone Link' $(if ($link) { "version $($link.Version)" } else { 'not installed; install it from the Microsoft Store' })

    $gateways = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'BTHENUM\{0000111f-*' })
    Note 'Paired phones (call audio)' ("{0}" -f $gateways.Count)
    foreach ($g in $gateways) {
        Note '  phone' ("{0} | status {1} | connected {2}" -f (Hide-Private $g.FriendlyName), $g.Status, (Get-DeviceProperty $g.InstanceId 'DEVPKEY_Device_IsConnected'))
    }

    foreach ($d in @(@(0, 'playback'), @(1, 'recording'))) {
        $id = [CallProbe.Devices]::DefaultId($d[0], 2)
        $name = if ($id) { (Hide-Private ([CallProbe.Devices]::Describe($id)).Name) } else { 'none set' }
        Say ([bool] $id) ("Default call $($d[1])") $name
    }

    Write-Host ''
    if ($script:blockers -gt 0) {
        Write-Host "$script:blockers item(s) need attention before testing. Send this report to Claude." -ForegroundColor Red
        return
    }
    Write-Host 'Everything needed is present.' -ForegroundColor Green

    if ($NoLaunch) { Write-Host 'Not opening Phone Link (-NoLaunch).'; return }
    Write-Host 'Opening Phone Link...'
    $opened = $false
    try {
        $app = ($link | Get-AppxPackageManifest).Package.Applications.Application
        $target = "shell:AppsFolder\$($link.PackageFamilyName)!$(@($app.Id)[0])"
        Start-Process explorer.exe -ArgumentList $target
        $opened = $true
    } catch {
        try { Start-Process 'ms-phone:'; $opened = $true } catch { Write-Host "Could not open it: $($_.Exception.Message)" -ForegroundColor Yellow }
    }

    if ($opened) {
        Write-Host ''
        Write-Host 'Your part now, in the Phone Link window:'
        Write-Host '  1. Sign in with your Microsoft account if it asks. Claude never sees it.'
        Write-Host '  2. Choose Android, then "Pair with QR code".'
        Write-Host '  3. On the spare phone install "Link to Windows" from the Play Store, open it, scan the code.'
        Write-Host '  4. Approve every permission the phone asks for, including Phone calls and Contacts.'
        Write-Host '  5. In Phone Link open Settings > Features > Calls and turn calls on.'
        Write-Host '     Windows will ask to pair over Bluetooth: confirm the same number on both screens.'
        Write-Host '  6. Tell Claude when the Calls tab shows a dial pad, then run 01-inspect.ps1.'
    }
}
finally { Stop-Report $report }
