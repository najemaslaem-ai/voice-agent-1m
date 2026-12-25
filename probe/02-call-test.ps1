<#
Step 2: two-way audio test inside a REAL call between two phones you own.
Uses no internet and no agent. Saves no audio. Installs nothing.
  -Test Uplink     plays random digits INTO the call; you type what the calling phone heard
  -Test Downlink   measures the caller's voice arriving on the PC
  -Test Echo       plays digits while the caller is silent and checks whether they come back
#>
[CmdletBinding()]
param([Parameter(Mandatory)] [ValidateSet('Uplink', 'Downlink', 'Echo')] [string] $Test)

. (Join-Path $PSScriptRoot 'common.ps1')
Initialize-Probe
$report = Start-Report ("report-02-$Test.txt")

function New-Digits { , @(1..4 | ForEach-Object { Get-Random -Minimum 1 -Maximum 7 }) }

function New-DigitAudio([int[]] $Digits) {
    try {
        Add-Type -AssemblyName System.Speech
        $voice = New-Object System.Speech.Synthesis.SpeechSynthesizer
        $memory = New-Object System.IO.MemoryStream
        try {
            $format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo 16000, ([System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen), ([System.Speech.AudioFormat.AudioChannel]::Mono)
            $voice.SetOutputToAudioStream($memory, $format)
            $voice.Rate = -3
            $voice.Speak(($Digits -join '. ') + '.')
            $voice.SetOutputToNull()
            $pcm = $memory.ToArray()
            if ([CallProbe.Signal]::Rms($pcm) -gt 0.001) { return , $pcm }
        } finally { $voice.Dispose(); $memory.Dispose() }
    } catch { Write-Host "No usable speech voice ($($_.Exception.Message))." }
    Write-Host 'Using beeps: each digit is that number of beeps.' -ForegroundColor Yellow
    , [CallProbe.Signal]::Beeps($Digits)
}

function Wait-Stream($Stream) {
    while (-not $Stream.Finished) { Start-Sleep -Milliseconds 50 }
    if ($Stream.Error) { throw $Stream.Error }
}

function Measure-Level($Stream, [double] $Seconds) {
    $end = (Get-Date).AddSeconds($Seconds)
    $null = $Stream.TakeLevelDb()
    while ((Get-Date) -lt $end) {
        if ($Stream.Finished) { throw "Listening stopped: $($Stream.Error)" }
        Start-Sleep -Milliseconds 50
    }
    $Stream.TakeLevelDb()
}

$playback = $null; $recording = $null
foreach ($id in (Get-CallEndpointIds)) {
    $e = [CallProbe.Devices]::Describe($id)
    if ($e.State -ne 'Active') { continue }
    if ($e.Flow -eq 'Playback') { if ($playback) { throw 'More than one phone is connected. Disconnect the other.' }; $playback = $id }
    if ($e.Flow -eq 'Recording') { if ($recording) { throw 'More than one phone is connected. Disconnect the other.' }; $recording = $id }
}
if ($Test -ne 'Downlink' -and -not $playback) { throw 'No active call playback endpoint. Is the call answered on the PC?' }
if ($Test -ne 'Uplink' -and -not $recording) { throw 'No active call recording endpoint. Is the call answered on the PC?' }

# The PC microphone may be mixed into the same call. If it is live, room sound could fake a pass.
if ($Test -ne 'Downlink') {
    foreach ($role in 0, 2) {
        $mic = [CallProbe.Devices]::DefaultId(1, $role)
        if (-not $mic -or $mic -eq $recording) { continue }
        $m = [CallProbe.Devices]::Describe($mic)
        if ($m.Problem -or -not $m.Muted) {
            throw "The PC microphone '$(Hide-Private $m.Name)' is not muted. Mute it in Windows Settings > System > Sound > (microphone), NOT in the call window, then retry. Unmute it afterwards."
        }
    }
}

Write-Host 'Before continuing: the caller is YOUR second phone, and this is the test line only.'
if ($Test -ne 'Downlink') { Write-Host 'This will play short sounds into the live call.' -ForegroundColor Yellow }
if ((Read-Host 'Type YES to start') -cne 'YES') { Write-Host 'Cancelled.'; return }

$stream = $null; $listener = $null
try {
    if ($Test -eq 'Uplink') {
        $silentRound = Get-Random -Minimum 1 -Maximum 4
        $correct = 0
        foreach ($round in 1..3) {
            $digits = New-Digits
            $pcm = New-DigitAudio $digits
            if ($round -eq $silentRound) { $pcm = New-Object byte[] $pcm.Length; $digits = @(0) }
            Write-Host "Round $round of 3: listen on the CALLING phone..."
            $stream = [CallProbe.CallStream]::Play($playback, $pcm)
            Wait-Stream $stream
            $stream.Dispose(); $stream = $null
            $heard = (Read-Host 'Digits heard, e.g. 3152 (0 = heard nothing)') -replace '\D', ''
            if ($heard -eq ($digits -join '')) { $correct++; Write-Host 'Match.' } else { Write-Host "No match (it was $($digits -join ''))." }
        }
        if ($correct -eq 3) { Write-Host 'UPLINK PASS: the PC can speak into the real call, and the silent control was silent.' -ForegroundColor Green }
        else { Write-Host "UPLINK NOT PROVEN: $correct of 3 rounds matched." -ForegroundColor Red }
    }
    elseif ($Test -eq 'Downlink') {
        $listener = [CallProbe.CallStream]::Listen($recording)
        $speak = @(); $quiet = @()
        foreach ($step in 'QUIET', 'SPEAK', 'QUIET', 'SPEAK', 'SPEAK', 'QUIET') {
            Write-Host $(if ($step -eq 'SPEAK') { '>>> Count aloud into the CALLING phone' } else { '--- Stay silent' })
            $null = Measure-Level $listener 1.2
            $db = Measure-Level $listener 2.5
            Write-Host ('      level {0:N0} dB' -f $db)
            if ($step -eq 'SPEAK') { $speak += $db } else { $quiet += $db }
        }
        $gap = ($speak | Measure-Object -Minimum).Minimum - ($quiet | Measure-Object -Maximum).Maximum
        if ($listener.TotalFrames -eq 0) { Write-Host 'DOWNLINK FAIL: the device opened but delivered no audio.' -ForegroundColor Red }
        elseif ($gap -ge 10) { Write-Host ('DOWNLINK PASS: speech is {0:N0} dB above silence in every step.' -f $gap) -ForegroundColor Green }
        else { Write-Host ('DOWNLINK NOT PROVEN: worst gap is {0:N0} dB, needs 10.' -f $gap) -ForegroundColor Red }
    }
    else {
        Write-Host 'Keep the calling phone silent, in a quiet place.'
        $pcm = New-DigitAudio (New-Digits)
        $listener = [CallProbe.CallStream]::Listen($recording)
        $null = Measure-Level $listener 1.2
        $floor = Measure-Level $listener 3
        if ($listener.TotalFrames -eq 0) { throw 'The recording device delivered no audio; run the Downlink test first.' }
        $stream = [CallProbe.CallStream]::Play($playback, $pcm)
        $highest = -200.0
        while (-not $stream.Finished) { $highest = [Math]::Max($highest, (Measure-Level $listener 0.4)) }
        if ($stream.Error) { throw $stream.Error }
        $highest = [Math]::Max($highest, (Measure-Level $listener 0.6))
        $rise = $highest - $floor
        if ($rise -lt 10) { Write-Host ('ECHO PASS: level rose only {0:N0} dB while playing.' -f $rise) -ForegroundColor Green }
        else { Write-Host ('ECHO FOUND: level rose {0:N0} dB while playing. The agent would hear itself.' -f $rise) -ForegroundColor Red }
    }
}
catch { Write-Host "STOPPED: $($_.Exception.Message)" -ForegroundColor Red }
finally {
    if ($stream) { $stream.Dispose() }
    if ($listener) { $listener.Dispose() }
    Write-Host 'Audio streams closed. Hang up the call yourself, and unmute the PC microphone if you muted it.'
}
