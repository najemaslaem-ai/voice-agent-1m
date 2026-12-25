# Shared helpers. Read-only.
$ErrorActionPreference = 'Stop'

function Initialize-Probe {
    if ($env:OS -ne 'Windows_NT') { throw 'This probe only runs on Windows.' }
    if ($PSVersionTable.PSVersion.Major -ne 5) { throw 'Run it with powershell.exe (Windows PowerShell 5.1), not pwsh.' }
    if (-not ('CallProbe.Devices' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'CallAudio.cs') }
}

# Removes Bluetooth addresses, and the phone's own name from call and A2DP device names.
function Hide-Private([string] $Text) {
    $t = $Text -replace '(?i)(?<![0-9a-f])([0-9a-f]{2}[:_-]){5}[0-9a-f]{2}(?![0-9a-f])', '<address>'
    $t = $t -replace '(?i)(?<![0-9a-f])[0-9a-f]{12}(?![0-9a-f])', '<address>'
    $t = $t -replace '\([^()]*(?:\([^()]*\)[^()]*)*?\s(Hands-Free HF Audio|A2DP SNK)\)', '(<phone> $1)'
    # A whole string that IS a device name, e.g. "Ahmad's A54 Hands-Free AG". Anchored at the
    # end on purpose: a report line carries text after the name, so this cannot eat a line.
    $t -replace '(?i)^.+?\s+(Hands-Free(\s+(AG|HF))?(\s+Audio)?|A2DP SNK)$', '<phone> $1'
}

# Removes the PowerShell transcript header (it carries the Windows user and computer
# name) and hides device addresses, so the saved report is safe to send.
function Protect-Report([string] $Path) {
    if (-not (Test-Path $Path)) { return }
    $drop = '^(\*{5,}|(Windows )?PowerShell transcript|GitCommitId|OS|Platform|Clipboard|Start time|End time|Username|RunAs User|Configuration Name|Machine|Host Application|Process ID|PSVersion|PSEdition|PSCompatibleVersions|BuildVersion|CLRVersion|WSManStackVersion|PSRemotingProtocolVersion|SerializationVersion|Host Version)'
    $kept = Get-Content -LiteralPath $Path | Where-Object { $_ -notmatch $drop } | ForEach-Object { Hide-Private $_ }
    Set-Content -LiteralPath $Path -Value $kept -Encoding UTF8
}

# Starts a scrubbed transcript. Returns the file path, or $null when unavailable.
function Start-Report([string] $Name) {
    $path = Join-Path $PSScriptRoot $Name
    try { Start-Transcript -Path $path -Force -ErrorAction Stop | Out-Null; return $path }
    catch { Write-Host "Could not save a report file: $($_.Exception.Message)"; return $null }
}

function Stop-Report($Path) {
    if (-not $Path) { return }
    try { Stop-Transcript | Out-Null } catch { }
    Protect-Report $Path
    Write-Host ""
    Write-Host "Report saved: $Path"
    Write-Host "Open it, read it, then send it to Claude."
}

function Get-DeviceProperty([string] $InstanceId, [string] $Key) {
    (Get-PnpDeviceProperty -InstanceId $InstanceId -KeyName $Key -ErrorAction SilentlyContinue).Data
}

# The two call-audio endpoints: driver BthHFAud whose parent is the phone's Audio Gateway
# service (0x111F). Looked up through Plug and Play because the normal audio device list can
# leave them out. A Bluetooth headset has a different parent service and is not matched.
$script:knownEndpoints = @{}
function Get-CallEndpointIds {
    $result = @()
    foreach ($ep in @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue)) {
        $instance = $ep.InstanceId
        if (-not $script:knownEndpoints.ContainsKey($instance)) {
            $isCall = $false
            $adapter = Get-DeviceProperty $instance 'DEVPKEY_Device_Parent'
            if ($adapter -and (Get-DeviceProperty $adapter 'DEVPKEY_Device_Service') -eq 'BthHFAud') {
                $service = Get-DeviceProperty $adapter 'DEVPKEY_Device_Parent'
                $isCall = "$service" -like 'BTHENUM\{0000111f-0000-1000-8000-00805f9b34fb}*'
            }
            $script:knownEndpoints[$instance] = $isCall
        }
        if ($script:knownEndpoints[$instance]) { $result += $instance.Substring('SWD\MMDEVAPI\'.Length) }
    }
    , $result
}

function Get-ProcessLabel([int] $ProcessId) {
    $name = (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue).ProcessName
    if (-not $name) { return "pid $ProcessId" }
    if ($name -ne 'svchost') { return $name }
    $services = @(Get-CimInstance Win32_Service -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue).Name -join '+'
    "svchost[$services]"
}
