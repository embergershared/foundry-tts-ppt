#Requires -Version 7.0
<#
.SYNOPSIS
Tests the logic of the demo's tuning window (scripts/DemoTuning.psm1), without opening it.

.DESCRIPTION
  1. The tool's arguments for a choice: --profile, --<setting>=<value> for the settings set
     (so -5% isn't read as an option), the run options.
  2. The error message read from the tool's stderr (JSON log lines, or an argparse line).
  3. The last choices saved and read back; a missing or broken file gives the defaults.
  4. The real tool (.venv) through Invoke-FoundryTts: profile list and profile check, which make no
     Azure call.
  5. The voice picker's filters, on a voice list shaped as voice list --json writes it (voice list
     itself calls Azure, so it isn't run here).
  6. Sample playback through MCI: it plays, loads no WPF (issue #29), and releases the file.
  7. Earlier output (issue #46): the question's text, what each answer runs, and the real tool's
     deck status and deck clean on a scratch folder (no Azure call).
  8. The progress window after Narrate (issue #45): its steps moved on by the tool's log lines, a
     failure, the buttons that open the results, and the window opened, fed and closed (no click
     needed; the buttons run stand-in actions, nothing is opened).
Run it from anywhere: PowerShell 7, Windows, with the tool installed in .venv.
#>
[CmdletBinding()]
param(
    [string] $WorkFolder = (Join-Path ([System.IO.Path]::GetTempPath()) 'demo-tuning-test')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Import-Module (Join-Path $root 'scripts\DemoTuning.psm1') -Force
$failures = 0

function Assert-True([bool] $Condition, [string] $Name) {
    if ($Condition) { Write-Host "PASS  $Name" }
    else { Write-Host "FAIL  $Name" -ForegroundColor Red; $script:failures++ }
}

function Assert-Equal($Expected, $Actual, [string] $Name) {
    $same = ($Expected -join "`u{1F}") -ceq ($Actual -join "`u{1F}")
    if (-not $same) { Write-Host "      expected: $($Expected -join ' | ')`n      actual:   $($Actual -join ' | ')" }
    Assert-True $same $Name
}

if (Test-Path $WorkFolder) { Remove-Item $WorkFolder -Recurse -Force }
New-Item -ItemType Directory -Path $WorkFolder | Out-Null

# 1. Arguments
$choice = New-TuningChoice -Deck 'C:\decks\Contoso overview.pptx' -VoiceProfile 'ava-hd'
Assert-Equal @('--profile', 'ava-hd') (ConvertTo-VoiceArguments -Choice $choice) 'no setting set: the profile only'
$choice.Settings['rate'] = ' -5% '
$choice.Settings['temperature'] = '0.6'
$choice.Settings['style'] = 'narrator'
Assert-Equal @('--profile', 'ava-hd', '--style=narrator', '--rate=-5%', '--temperature=0.6') `
(ConvertTo-VoiceArguments -Choice $choice) 'settings in the = form, trimmed, in the tool''s order'
Assert-Equal @('deck', 'narrate', 'C:\decks\Contoso overview.pptx', '--profile', 'ava-hd', '--style=narrator', '--rate=-5%', '--temperature=0.6', '--auto-advance') `
(ConvertTo-NarrateArguments -Choice $choice) 'narrate: the deck, the settings, auto-advance'
$choice.Video = $true
Assert-True ((ConvertTo-NarrateArguments -Choice $choice) -contains '--video') 'video: --video'
Assert-True (-not ((ConvertTo-NarrateArguments -Choice $choice) -contains '--auto-advance')) 'video: no separate --auto-advance (it implies it)'
$choice.Video = $false
$choice.AutoAdvance = $false
Assert-True (-not ((ConvertTo-NarrateArguments -Choice $choice) -contains '--auto-advance')) 'auto-advance off: not passed'
$empty = New-TuningChoice -Deck 'd.pptx'
Assert-Equal @('deck', 'narrate', 'd.pptx', '--auto-advance') (ConvertTo-NarrateArguments -Choice $empty) 'no profile: the tool''s default'
Assert-Equal '0.6' (Format-SettingValue 0.6) 'a number is shown with a dot'
$french = [cultureinfo]::CurrentCulture
try {
    [cultureinfo]::CurrentCulture = 'fr-FR'
    Assert-Equal '0.6' (Format-SettingValue 0.6) 'a number is shown with a dot, even in fr-FR'
}
finally { [cultureinfo]::CurrentCulture = $french }
$choice.Settings['volume'] = '80'
Assert-True ((ConvertTo-VoiceArguments -Choice $choice) -contains '--volume=80') 'volume: --volume=80'

# 1b. Sliders (issue #31): position -> value, and value -> position.
Assert-Equal '1.2' (ConvertTo-SliderText -Name rate -Position 120) 'rate slider 120: multiplier 1.2'
Assert-Equal '1' (ConvertTo-SliderText -Name rate -Position 100) 'rate slider 100: 1 (normal)'
Assert-Equal '0.55' (ConvertTo-SliderText -Name rate -Position 55) 'rate slider 55: 0.55'
Assert-Equal '+10%' (ConvertTo-SliderText -Name pitch -Position 10) 'pitch slider 10: +10%'
Assert-Equal '-15%' (ConvertTo-SliderText -Name pitch -Position -15) 'pitch slider -15: -15%'
Assert-Equal '0%' (ConvertTo-SliderText -Name pitch -Position 0) 'pitch slider 0: 0% (normal)'
Assert-Equal '80' (ConvertTo-SliderText -Name volume -Position 80) 'volume slider 80: 80'
try {
    [cultureinfo]::CurrentCulture = 'fr-FR'
    Assert-Equal '1.25' (ConvertTo-SliderText -Name rate -Position 125) 'rate slider: a dot, even in fr-FR'
}
finally { [cultureinfo]::CurrentCulture = $french }
$cases = @(
    @('rate', '1.2', 120), @('rate', '-5%', 95), @('rate', '+50%', 150), @('rate', 'slow', 64), @('rate', 'X-Fast', 200),
    @('rate', '3', $null), @('rate', '+1', $null), @('rate', 'faster', $null),
    @('pitch', '+10%', 10), @('pitch', '-20%', -20), @('pitch', 'high', 20), @('pitch', '+2st', $null), @('pitch', '200Hz', $null), @('pitch', '+80%', $null),
    @('volume', '80', 80), @('volume', '-10', 90), @('volume', '-25%', 75), @('volume', 'soft', 40), @('volume', 'default', 100),
    @('volume', '120', $null), @('volume', '+10', $null), @('volume', '', $null)
)
foreach ($case in $cases) {
    $name, $text, $expected = $case
    $actual = ConvertFrom-SliderText -Name $name -Text $text
    Assert-True ($actual -eq $expected) "$name '$text' -> slider $(if ($null -eq $expected) { 'unchanged' } else { $expected })$(if ($actual -ne $expected) { " (got $actual)" })"
}
$ranges = @{ rate = 50..200; pitch = -50..50; volume = 0..100 }
foreach ($name in 'rate', 'pitch', 'volume') {
    $back = foreach ($position in $ranges[$name]) {
        $text = ConvertTo-SliderText -Name $name -Position $position
        $read = ConvertFrom-SliderText -Name $name -Text $text
        if ($read -ne $position) { "$position->$text->$read" }
    }
    Assert-True (-not $back) "${name}: a slider's value moves it back to the same place$(if ($back) { " ($($back -join ', '))" })"
}

# 2. Error messages
$lines = @(
    '{"time": "t", "level": "INFO", "logger": "foundry_tts", "message": "Deck read."}',
    '{"time": "t", "level": "ERROR", "logger": "foundry_tts", "message": "Profile ''x'': rate doesn''t apply."}'
)
Assert-Equal "Profile 'x': rate doesn't apply." (Get-ToolErrorMessage -Lines $lines) 'the last ERROR log line'
Assert-Equal 'foundry-tts profile check: error: argument --rate: expected one argument' `
(Get-ToolErrorMessage -Lines @('usage: foundry-tts profile check [-h]', 'foundry-tts profile check: error: argument --rate: expected one argument')) 'an argparse error: its last line'
Assert-True ($null -eq (Get-ToolErrorMessage -Lines @('{"level": "INFO", "message": "ok"}'))) 'no error: nothing'

# 2b. Logs (issue #40): the tool's JSON lines shown readable in the console and kept in a file.
$info = Format-ToolLogLine -Line '{"time": "2026-11-24T16:08:27.182945+00:00", "level": "INFO", "logger": "foundry_tts.deck_synth", "message": "Sample saved.", "slide": 1, "path": "C:\\out\\Contoso – Final\\sample.mp3", "settings": {}, "seconds": 12.46}'
$clock = [datetimeoffset]::Parse('2026-11-24T16:08:27+00:00').ToLocalTime().ToString('HH:mm:ss')
Assert-Equal "$clock INFO    Sample saved.  slide=1 path=`"C:\out\Contoso – Final\sample.mp3`" settings={} seconds=12.46" $info.Text 'a log line: local time, level, message, then its fields'
Assert-Equal 'INFO' $info.Level 'a log line: its level'
$crash = Format-ToolLogLine -Line '{"time": "2026-11-24T16:08:27+00:00", "level": "ERROR", "logger": "foundry_tts", "message": "Unexpected error: FileNotFoundError: x", "command": "deck sample", "exception": "Traceback (most recent call last):\n  File \"a.py\"\nFileNotFoundError: x"}'
Assert-Equal 'ERROR' $crash.Level 'an error line: ERROR'
Assert-True ($crash.Text -like "*Unexpected error: FileNotFoundError: x  command=`"deck sample`"`n    Traceback (most recent call last):`n      File `"a.py`"`n    FileNotFoundError: x") 'an error line: the traceback indented below it'
Assert-Equal 'Traceback (most recent call last):' (Format-ToolLogLine -Line 'Traceback (most recent call last):').Text 'a line that isn''t JSON: as it is'
Assert-Equal '' (Format-ToolLogLine -Line '{not json').Level 'broken JSON: shown as it is, no level'
Assert-Equal '--:--:-- WARNING Odd.' (Format-ToolLogLine -Line '{"time": "t", "level": "WARNING", "message": "Odd."}').Text 'a time that can''t be read: dashes'
$french = [cultureinfo]::CurrentCulture
try {
    [cultureinfo]::CurrentCulture = 'fr-FR'
    Assert-True ((Format-ToolLogLine -Line '{"time": "t", "level": "INFO", "message": "m", "seconds": 1.5}').Text -like '*seconds=1.5') 'a number field with a dot, even in fr-FR'
}
finally { [cultureinfo]::CurrentCulture = $french }

$logFile = Join-Path $WorkFolder 'logs\demo-test.log'
Set-DemoLog -Path $logFile
Assert-Equal $logFile (Get-DemoLog) 'the log file is set'
Assert-True ((Get-LogHint) -like "*$logFile") 'the error hint names the log file'
Write-DemoLog INFO 'Launcher step.' @{ deck = 'C:\decks\Présentation – Contoso .pptx' } 6>$null
$kept = @(Get-Content -LiteralPath $logFile -Encoding utf8)
$entry = $kept[-1] | ConvertFrom-Json
Assert-True ($entry.logger -eq 'demo' -and $entry.level -eq 'INFO' -and $entry.message -eq 'Launcher step.') 'a launcher line: JSON in the file, logger demo'
Assert-Equal 'C:\decks\Présentation – Contoso .pptx' $entry.deck 'a launcher line: accents and dashes kept in the file'
$shown = Write-DemoLog ERROR 'Stopped.' -FileOnly 6>&1
Assert-True (-not $shown -and (Get-Content -LiteralPath $logFile -Encoding utf8 -Tail 1 | ConvertFrom-Json).message -eq 'Stopped.') 'FileOnly: in the file, not in the console'

# A fake tool (Python, no Azure) that logs on stderr and gives a path with an en dash and an accent
# on stdout: the lines are shown as they come, kept in the file, and the path comes back unchanged.
$fake = Join-Path $WorkFolder 'fake_tool.py'
Set-Content -LiteralPath $fake -Encoding utf8 -Value @'
import json, sys, time
def log(level, message, **fields):
    print(json.dumps({"time": "2026-11-24T16:00:00+00:00", "level": level, "logger": "fake", "message": message, **fields}, ensure_ascii=False), file=sys.stderr, flush=True)
mode = sys.argv[1]
log("INFO", "Started.", mode=mode)
if mode == "ok":
    print("C:\\out\\Présentation – Contoso\\sample.mp3", flush=True)
    log("INFO", "Done.")
    sys.exit(0)
if mode == "slow":
    time.sleep(0.5)
    log("INFO", "Done.")
    sys.exit(0)
if mode == "error":
    log("ERROR", "Slide 9 doesn't exist.")
    sys.exit(1)
print("Traceback (most recent call last):", file=sys.stderr)
print("RuntimeError: boom", file=sys.stderr)
sys.exit(3)
'@
$python = Join-Path $root '.venv\Scripts\python.exe'
$lines = [System.Collections.Generic.List[string]]::new()
$ok = Invoke-FoundryTts -Tool $python -Root $root -Arguments @($fake, 'ok') -OnLine { param($Line, $IsLog) $lines.Add("$IsLog $Line") } 6>$null
Assert-True ($ok.ExitCode -eq 0 -and $null -eq $ok.Error) 'fake tool ok: exit 0, no error'
Assert-Equal @('C:\out\Présentation – Contoso\sample.mp3') $ok.Output 'fake tool ok: the stdout path comes back with its accent and en dash'
Assert-Equal 3 $lines.Count 'fake tool ok: OnLine runs for every line (2 logs, 1 output)'
Assert-Equal 2 @($lines | Where-Object { $_ -like 'True {*' }).Count 'fake tool ok: OnLine gets each log line, marked as one'
Assert-True ($lines -contains 'False C:\out\Présentation – Contoso\sample.mp3') 'fake tool ok: OnLine gets the output line, not marked as a log'
$waits = [System.Collections.Generic.List[int]]::new()
$slow = Invoke-FoundryTts -Tool $python -Root $root -Arguments @($fake, 'slow') -OnWait { $waits.Add(1) } 6>$null
Assert-True ($slow.ExitCode -eq 0 -and $waits.Count -ge 3) "a tool that works a while: OnWait runs meanwhile ($($waits.Count) times), so a window repaints"
$kept = @(Get-Content -LiteralPath $logFile -Encoding utf8 | ForEach-Object { $_ | ConvertFrom-Json })
Assert-Equal @('Running foundry-tts.', 'Started.', 'Done.', 'foundry-tts done.') @($kept | Select-Object -Last 4 | ForEach-Object message) 'fake tool ok: the run and its logs kept in the file, in order'
$failed = Invoke-FoundryTts -Tool $python -Root $root -Arguments @($fake, 'error') 6>$null
Assert-True ($failed.ExitCode -eq 1 -and $failed.Error -eq "Slide 9 doesn't exist.") 'fake tool error: the tool''s message'
$lastLine = Get-Content -LiteralPath $logFile -Encoding utf8 -Tail 1 | ConvertFrom-Json
Assert-True ($lastLine.level -eq 'ERROR' -and $lastLine.exit_code -eq 1) 'fake tool error: the failure and its exit code logged'
$crashed = Invoke-FoundryTts -Tool $python -Root $root -Arguments @($fake, 'crash') 6>$null
Assert-True ($crashed.ExitCode -eq 3 -and $crashed.Error -eq 'RuntimeError: boom') 'fake tool crash without JSON: its last line'
Assert-True ((Get-Content -LiteralPath $logFile -Encoding utf8 -Raw) -match 'Traceback \(most recent call last\):') 'fake tool crash: the raw lines kept in the file'
Set-DemoLog -Path $null

# 3. Last choices
$statePath = Join-Path $WorkFolder 'state\tuning.json'
$fresh = Read-TuningChoice -Path $statePath
Assert-True ($fresh.Deck -eq '' -and $fresh.AutoAdvance -and $fresh.SlideShow -and -not $fresh.Video) 'no file: the defaults'
$choice.Settings['instructions'] = 'Calme, posé.'
Save-TuningChoice -Choice $choice -Path $statePath
$back = Read-TuningChoice -Path $statePath
Assert-Equal $choice.Deck $back.Deck 'saved and read back: the deck'
Assert-Equal $choice.Profile $back.Profile 'saved and read back: the profile'
Assert-Equal @($choice.Settings.Values) @($back.Settings.Values) 'saved and read back: the settings, accents kept'
Assert-True ($back.AutoAdvance -eq $false -and $back.Video -eq $false -and $back.SlideShow) 'saved and read back: the run options'
Set-Content -LiteralPath $statePath -Value '{ not json'
$broken = Read-TuningChoice -Path $statePath -WarningVariable warned -WarningAction SilentlyContinue
Assert-True ($broken.Deck -eq '' -and @($warned).Count -eq 1) 'a broken file: a warning and the defaults'

# 4. The real tool, no Azure call
$tool = Join-Path $root '.venv\Scripts\foundry-tts.exe'
$listing = Invoke-FoundryTts -Tool $tool -Root $root -Arguments @('profile', 'list')
Assert-True ($listing.ExitCode -eq 0) 'profile list runs'
$data = $listing.Output -join "`n" | ConvertFrom-Json
Assert-True ($data.default -and @($data.profiles).Count -ge 1) 'profile list: a default and profiles'
$check = Invoke-FoundryTts -Tool $tool -Root $root -Arguments (@('profile', 'check') + (ConvertTo-VoiceArguments -Choice (New-TuningChoice -VoiceProfile $data.default)))
Assert-True ($check.ExitCode -eq 0 -and $null -eq $check.Error) 'profile check of the default profile passes'
$refused = New-TuningChoice -VoiceProfile 'marin-presenter'
$refused.Settings['rate'] = '-5%'
$bad = Invoke-FoundryTts -Tool $tool -Root $root -Arguments (@('profile', 'check') + (ConvertTo-VoiceArguments -Choice $refused))
Assert-True ($bad.ExitCode -eq 1 -and $bad.Error -like "*rate doesn't apply to the openai engine*") 'profile check: a setting the engine refuses, with the reason'
$accented = New-TuningChoice -VoiceProfile 'marin-presenter'
$accented.Settings['instructions'] = 'Calme et posé.'
$utf8 = Invoke-FoundryTts -Tool $tool -Root $root -Arguments (@('profile', 'check') + (ConvertTo-VoiceArguments -Choice $accented))
Assert-Equal 'Calme et posé.' (($utf8.Output -join "`n" | ConvertFrom-Json).settings.instructions) 'accents come back from the tool unchanged'
# The real tool's logs reach the log file (issue #40: they used to be dropped).
$realLog = Join-Path $WorkFolder 'logs\real.log'
Set-DemoLog -Path $realLog
$null = Invoke-FoundryTts -Tool $tool -Root $root -Arguments (@('profile', 'check') + (ConvertTo-VoiceArguments -Choice $refused)) 6>$null
$realLines = @(Get-Content -LiteralPath $realLog -Encoding utf8 | ForEach-Object { $_ | ConvertFrom-Json })
Assert-True (@($realLines | Where-Object { $_.logger -like 'foundry_tts*' -and $_.level -eq 'ERROR' -and $_.message -like "*rate doesn't apply*" }).Count -eq 1) 'the real tool''s error line is kept in the log file'
Set-DemoLog -Path $null

# 6. Sample playback (issue #29): MCI plays it, WPF is never loaded (it would switch a DPI-unaware
#    process to DPI-aware and break the window's layout), and stopping releases the file.
function New-ToneWav([string] $Path, [double] $Seconds = 2.0, [int] $SampleRate = 24000) {
    $samples = [int] ($Seconds * $SampleRate)
    $stream = [System.IO.MemoryStream]::new()
    $writer = [System.IO.BinaryWriter]::new($stream)
    $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF')); $writer.Write([int] (36 + $samples * 2))
    $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt ')); $writer.Write([int] 16); $writer.Write([int16] 1)
    $writer.Write([int16] 1); $writer.Write([int] $SampleRate); $writer.Write([int] ($SampleRate * 2))
    $writer.Write([int16] 2); $writer.Write([int16] 16)
    $writer.Write([Text.Encoding]::ASCII.GetBytes('data')); $writer.Write([int] ($samples * 2))
    for ($i = 0; $i -lt $samples; $i++) { $writer.Write([int16] (2000 * [math]::Sin(2 * [math]::PI * 440 * $i / $SampleRate))) }
    $writer.Flush()
    [IO.File]::WriteAllBytes($Path, $stream.ToArray())
    $writer.Dispose()
}
$tone = Join-Path $WorkFolder 'sample.wav'
New-ToneWav -Path $tone
Start-SamplePlayback -Path $tone
Assert-Equal 'playing' (Get-SamplePlaybackMode) 'a sample plays'
# The check is on what playing does: a WPF MediaPlayer gives the thread a WPF dispatcher (and makes a
# DPI-unaware process DPI-aware). A plain pwsh process doesn't load WindowsBase, where the Dispatcher type
# lives, so the test loads it; loading the assembly creates no dispatcher.
Add-Type -AssemblyName WindowsBase
$dispatcher = [System.Windows.Threading.Dispatcher]::FromThread([System.Threading.Thread]::CurrentThread)
Assert-True ($null -eq $dispatcher) 'playing a sample starts no WPF media player (no WPF dispatcher on the thread)'
Start-SamplePlayback -Path $tone
Assert-Equal 'playing' (Get-SamplePlaybackMode) 'a second sample replaces the first'
Stop-SamplePlayback
Assert-True ($null -eq (Get-SamplePlaybackMode)) 'stopped: nothing open'
$released = $true
try { [IO.File]::WriteAllBytes($tone, [byte[]] @(0)) } catch { $released = $false }
Assert-True $released 'stopped: the file can be replaced'
Stop-SamplePlayback
Assert-True $true 'stopping with nothing open is harmless'
$missing = $false
try { Start-SamplePlayback -Path (Join-Path $WorkFolder 'nothing.mp3') } catch { $missing = $_.Exception.Message -like 'MCI*failed*' }
Assert-True $missing 'a file that can''t be played: an MCI error (the window then opens the default player)'

# 5. The voice picker's logic, on a voice list shaped as foundry-tts voice list --json writes it
$listingLines = @(
    '{"voices": [',
    '{"name": "en-GB-SoniaNeural", "display_name": "Sonia", "locale": "en-GB", "gender": "Female", "family": "standard", "model": "Monolingual", "status": "GA", "styles": ["cheerful", "sad"]},',
    '{"name": "en-US-Ava:DragonHDLatestNeural", "display_name": "Ava Dragon HD Latest", "locale": "en-US", "gender": "Female", "family": "Dragon HD", "model": "HDLatest", "status": "GA", "styles": []},',
    '{"name": "en-US-Grant:MAI-Voice-2.1", "display_name": "Grant MAI-Voice-2.1", "locale": "en-US", "gender": "Male", "family": "MAI-Voice", "model": "MAI-Voice-2.1", "status": "Preview", "styles": ["educational", "narrator"]}',
    ']}'
)
$voices = ConvertFrom-VoiceListing -Lines $listingLines
Assert-Equal 3 $voices.Count 'voice list: every voice read'
Assert-Equal 3 (Select-TuningVoice -Voices $voices).Count 'no filter: every voice'
Assert-Equal 3 (Select-TuningVoice -Voices $voices -Language 'All' -Gender 'All' -Family 'All').Count 'All: every voice'
Assert-Equal @('en-US-Ava:DragonHDLatestNeural', 'en-US-Grant:MAI-Voice-2.1') (Select-TuningVoice -Voices $voices -Language 'en-US').name 'language: that locale only'
Assert-Equal @('en-US-Grant:MAI-Voice-2.1') (Select-TuningVoice -Voices $voices -Language 'en-US' -Gender 'Male').name 'filters add up'
Assert-Equal @('en-US-Grant:MAI-Voice-2.1') (Select-TuningVoice -Voices $voices -Search ' NARRATOR ').name 'search: a style, case and spaces ignored'
Assert-Equal @('en-US-Ava:DragonHDLatestNeural') (Select-TuningVoice -Voices $voices -Search 'dragon hd').name 'search: the display name'
Assert-Equal @('en-US-Ava:DragonHDLatestNeural') (Select-TuningVoice -Voices $voices -Family 'Dragon HD').name 'family'
Assert-Equal 0 (Select-TuningVoice -Voices $voices -Search 'nobody').Count 'search with no match: no voice'
Assert-Equal @('All', 'en-GB', 'en-US') (Get-VoiceFilterValues -Voices $voices -Property 'locale') 'filter values: All, then sorted and unique'
Assert-Equal 'en-US-Grant:MAI-Voice-2.1' (Find-TuningVoice -Voices $voices -Name 'en-us-grant:mai-voice-2.1').name 'find a voice: case ignored'
Assert-True ($null -eq (Find-TuningVoice -Voices $voices -Name 'en-US-Nobody')) 'find an unknown voice: none'
Assert-True ($null -eq (Find-TuningVoice -Voices $voices -Name '')) 'find with no name: none'

# 7. Earlier output (issue #46): the question's text, the answers, and deck status / clean for real
$complete = [pscustomobject]@{
    state = 'complete'; slides = 12; folder = 'C:\out\Contoso'; created = '2026-11-11T15:00:00'
    voice = 'en-US-Ava:DragonHDLatestNeural'; narrated = @('C:\out\Contoso\Contoso.narrated.pptx'); problems = @()
}
$text = Format-EarlierOutput -Status $complete
Assert-True ($text -like 'This deck was narrated before on 2026-11-11 15:00 with en-US-Ava:DragonHDLatestNeural: the audio of 12 slides is there.*') 'earlier output: a finished run, its date and voice'
Assert-True ($text -like '*Also there: Contoso.narrated.pptx.*Folder: C:\out\Contoso*') 'earlier output: the narrated copy and the folder'
Assert-True ($text -like '*Resume: *Delete and restart: *Cancel: *') 'earlier output: the three answers explained'
$stopped = [pscustomobject]@{ state = 'stopped'; slides = 1; folder = 'C:\out\Contoso'; created = $null; voice = $null; narrated = @(); problems = @('bad manifest') }
$text = Format-EarlierOutput -Status $stopped
Assert-True ($text -like 'A narration of this deck stopped before the end: the audio of 1 slide is there.*') 'earlier output: a stopped run'
Assert-True (($text -notlike '*Also there*') -and ($text -like '*Problem: bad manifest*')) 'earlier output: no narrated copy, the problem shown'

$calls = [System.Collections.Generic.List[string]]::new()
function New-FakeInvoke([string] $State, [int] $CleanExit = 0) {
    {
        param($Message, $Arguments)
        $calls.Add($Arguments[1])
        if ($Arguments[1] -eq 'status') { [pscustomobject]@{ ExitCode = 0; Output = @("{`"state`": `"$State`", `"slides`": 2, `"folder`": `"x`"}"); Error = $null } }
        else { [pscustomobject]@{ ExitCode = $CleanExit; Output = @('{}'); Error = 'locked' } }
    }.GetNewClosure()
}
$script:asked = $false
$answer = Resolve-EarlierOutput -Deck 'd.pptx' -Invoke (New-FakeInvoke 'none') -Ask { $script:asked = $true; 'Restart' } 6>$null
Assert-Equal 'None' $answer 'no earlier output: None'
Assert-True (-not $script:asked) 'no earlier output: the question isn''t shown'
foreach ($case in @(@('Resume', 'status'), @('Restart', 'status|clean'), @('Cancel', 'status'), @('', 'status'))) {
    $calls.Clear()
    $given = $case[0]
    $answer = Resolve-EarlierOutput -Deck 'd.pptx' -Invoke (New-FakeInvoke 'stopped') -Ask { $given }.GetNewClosure() 6>$null
    $expected = if ($given) { $given } else { 'Cancel' }
    Assert-Equal $expected $answer "earlier output, answer '$given': $expected"
    Assert-Equal $case[1] ($calls -join '|') "earlier output, answer '$given': tool calls $($case[1])"
}
# As in the window: -Invoke made inside the module, writing to a $status label of its caller's
# scope. A variable of Resolve-EarlierOutput named $status hid it ("property 'Text' cannot be found").
$shown = & (Get-Module DemoTuning) {
    $status = [pscustomobject]@{ Text = '' }
    $null = Resolve-EarlierOutput -Deck 'd.pptx' -Ask { 'Restart' } -Invoke {
        param($Message, $Arguments)
        $status.Text = $Message
        [pscustomobject]@{ ExitCode = 0; Output = @('{"state": "stopped", "slides": 1, "folder": "x"}'); Error = $null }
    } 6>$null
    $status.Text
}
Assert-Equal 'Deleting the earlier output…' $shown 'delete and restart in the window: the window''s status line is written'
$failed = $null
try { Resolve-EarlierOutput -Deck 'd.pptx' -Invoke (New-FakeInvoke 'complete' 1) -Ask { 'Restart' } 6>$null | Out-Null } catch { $failed = $_.Exception.Message }
Assert-Equal "The earlier output can't be deleted: locked" $failed 'delete and restart: a file that can''t be deleted stops it'

# The real tool, on a folder made to look like a stopped run (deck status and clean make no Azure call).
$runFolder = Join-Path $WorkFolder 'run'
New-Item -ItemType Directory -Path $runFolder | Out-Null
[IO.File]::WriteAllBytes((Join-Path $runFolder 'slide-01.mp3'), [byte[]] @(1))
[IO.File]::WriteAllBytes((Join-Path $runFolder 'sample.mp3'), [byte[]] @(1))
$realDeck = Join-Path $WorkFolder 'Contoso talk.pptx'
$realInvoke = { param($Message, $Arguments) Invoke-FoundryTts -Tool $tool -Root $root -Arguments ($Arguments + @('--out', $runFolder)) }
$answer = Resolve-EarlierOutput -Deck $realDeck -Invoke $realInvoke -Ask { param($Status) $script:seen = $Status; 'Restart' } 6>$null
Assert-Equal 'Restart' $answer 'real tool: a stopped run found, then deleted'
Assert-Equal @('stopped', 1) @($script:seen.state, $script:seen.slides) 'real tool: deck status read as JSON'
Assert-Equal @('sample.mp3') @(Get-ChildItem -LiteralPath $runFolder -Name) 'real tool: the slide audio deleted, the sample kept'
Assert-Equal 'None' (Resolve-EarlierOutput -Deck $realDeck -Invoke $realInvoke -Ask { 'Cancel' } 6>$null) 'real tool: nothing left, no question'

# 8. The progress window after Narrate (issue #45): the tool's log lines, as deck narrate writes them.
function ConvertTo-LogLine([string] $Message, [hashtable] $Fields = @{}, [string] $Level = 'INFO') {
    $entry = [ordered]@{ time = '2026-11-30T10:00:00+00:00'; level = $Level; logger = 'foundry_tts.deck_synth'; message = $Message }
    foreach ($key in $Fields.Keys) { $entry[$key] = $Fields[$key] }
    $entry | ConvertTo-Json -Compress
}
function Get-StepStates($Progress) { @($Progress.Steps | ForEach-Object { "$($_.Key)=$($_.State)" }) }
$run = New-TuningChoice -Deck 'C:\decks\Contoso overview.pptx'
$progress = New-NarrateProgress -Choice $run
Assert-Equal @('read=running', 'audio=pending', 'embed=pending', 'show=pending') (Get-StepStates $progress) 'progress: the steps of a run with the Slide Show, the first running'
$run.Video = $true
$run.SlideShow = $false
Assert-Equal @('read', 'audio', 'embed', 'video') @((New-NarrateProgress -Choice $run).Steps.Key) 'progress: a video step when asked, no Slide Show step when not'
Assert-Equal 0 (Get-NarrateProgressPercent -Progress $progress) 'progress: 0% at the start'
Assert-True (-not (Update-NarrateProgress -Progress $progress -Line 'Traceback (most recent call last):')) 'progress: a line that isn''t JSON changes nothing'
Assert-True (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'Deck read.' @{ slides = 5; to_say = 4; to_synthesize = 3 })) 'progress: a log line is read'
Assert-Equal @('read=done', 'audio=running', 'embed=pending', 'show=pending') (Get-StepStates $progress) 'Deck read.: the notes read, the audio running'
Assert-Equal '5 slides, 4 with notes to say' $progress.Steps[0].Detail 'Deck read.: the slides and those to say'
[void] (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'Slide audio reused: its requests are unchanged.' @{ slide = 1 }))
[void] (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'Slide audio saved.' @{ slide = 2; seconds = 12.5 }))
Assert-Equal '2 of 4 slides: 1 made, 1 reused' $progress.Steps[1].Detail 'slide audio: counted, made and reused'
Assert-Equal 37 (Get-NarrateProgressPercent -Progress $progress) 'progress: one step of four done, and half the slides (37%)'
[void] (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'The deck is big.' @{} 'WARNING'))
Assert-Equal 'WARNING: The deck is big.' $progress.LastMessage 'the latest line: a warning says so'
[void] (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'Manifest saved.' @{ slides = 4 }))
Assert-Equal @('read=done', 'audio=done', 'embed=running', 'show=pending') (Get-StepStates $progress) 'Manifest saved.: the audio done, PowerPoint embedding'
[void] (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'Exporting the video; this takes a while.'))
Assert-Equal @('read=done', 'audio=done', 'embed=done', 'show=pending') (Get-StepStates $progress) 'video started, without a video step: the embedding done, nothing else'
[void] (Update-NarrateProgress -Progress $progress -Line (ConvertTo-LogLine 'Narrated deck saved.' @{ path = 'C:\out\c.narrated.pptx'; slides = 4; seconds = 75.4 }))
Assert-Equal '4 slides, 1:15 of narration' $progress.Steps[2].Detail 'Narrated deck saved.: the slides and the narration''s length'
Assert-Equal 'C:\out\c.narrated.pptx' $progress.Narrated 'Narrated deck saved.: the copy''s path kept'
Assert-Equal 75 (Get-NarrateProgressPercent -Progress $progress) 'progress: three steps of four (75%)'
$failedStep = Complete-NarrateProgress -Progress $progress -Failed
Assert-True ($failedStep.Key -eq 'show' -and $failedStep.State -eq 'failed') 'a failure with no step running: the next step fails'
$video = New-NarrateProgress -Choice $run
foreach ($line in @(
        (ConvertTo-LogLine 'Deck read.' @{ slides = 5; to_say = 2 }),
        (ConvertTo-LogLine 'Manifest saved.'),
        (ConvertTo-LogLine 'Exporting the video; this takes a while.'))) { [void] (Update-NarrateProgress -Progress $video -Line $line) }
Assert-Equal @('read=done', 'audio=done', 'embed=done', 'video=running') (Get-StepStates $video) 'video started: the embedding done, the video running'
[void] (Update-NarrateProgress -Progress $video -Line (ConvertTo-LogLine 'Video exported.' @{ path = 'C:\out\c.narrated.mp4'; bytes = 15728640 }))
Assert-Equal '15 MB' $video.Steps[3].Detail 'Video exported.: its size'
Assert-Equal 'C:\out\c.narrated.mp4' $video.Video 'Video exported.: the video''s path kept'
Assert-Equal @('Play the Slide Show', 'Open in PowerPoint', 'Show in folder') @((Get-NarratedActions -Narrated 'C:\out\c.narrated.pptx').Keys) 'results: the copy in Slide Show or PowerPoint, and its folder'
Assert-Equal @('Play the Slide Show', 'Open in PowerPoint', 'Play the video', 'Show in folder') @((Get-NarratedActions -Narrated 'C:\out\c.narrated.pptx' -Video 'C:\out\c.narrated.mp4').Keys) 'results: the video too, when one was made'
$broken = New-NarrateProgress -Choice $run
[void] (Update-NarrateProgress -Progress $broken -Line (ConvertTo-LogLine 'Deck read.' @{ slides = 5; to_say = 2 }))
Assert-Equal 'audio' (Complete-NarrateProgress -Progress $broken -Failed).Key 'a failure: the running step fails'
Assert-Equal @('read=done', 'audio=failed', 'embed=pending', 'video=pending') (Get-StepStates $broken) 'a failure: the steps after it stay pending'
Assert-Equal @('0:07', '12:05', '1:02:03') @((Format-Duration ([timespan]::FromSeconds(7))), (Format-Duration ([timespan]::FromSeconds(725))), (Format-Duration ([timespan]::FromSeconds(3723)))) 'durations: m:ss, then h:mm:ss'

# The window itself: opened, fed the lines, ended, and closed without a click.
$window = Show-NarrateProgressWindow -Progress (New-NarrateProgress -Choice (New-TuningChoice -Deck 'C:\decks\Contoso overview.pptx'))
Assert-True ($window.Form.Visible -and -not $window.Close.Enabled) 'window: shown, Close off while the run goes on'
$window.Form.Close()
Assert-True $window.Form.Visible 'window: it can''t be closed while the run goes on'
Update-NarrateProgressWindow -Window $window -Line (ConvertTo-LogLine 'Deck read.' @{ slides = 5; to_say = 2 })
Assert-Equal '✓' $window.Marks[0].Text 'window: a done step is ticked'
Assert-True ($window.Titles[1].Font.Bold) 'window: the running step in bold'
Assert-Equal '0 of 2 slides: 0 made, 0 reused' $window.Details[1].Text 'window: the running step''s detail'
Assert-Equal 'Deck read.' $window.Last.Text 'window: the latest log line'
Assert-Equal 25 $window.Bar.Value 'window: the bar follows the steps'
Update-NarrateProgressWindow -Window $window -ClockOnly
Assert-True ($window.Clock.Text -like 'Elapsed: 0:0*') 'window: the clock runs'
Complete-NarrateProgressWindow -Window $window -Message 'The demo stopped: Slide 4: 401.' -Failed
Assert-True ($window.Close.Enabled -and $window.Marks[1].Text -eq '✗') 'window: a failure marks its step and turns Close on'
Assert-True ($window.Status.Text -like 'The demo stopped: Slide 4: 401.*') 'window: the failure''s reason in the status line'
Assert-Equal 0 @($window.Actions).Count 'window: a failure offers no results to open'
Close-NarrateProgressWindow -Window $window
Assert-True $window.Form.IsDisposed 'window: closed and released'

# A run that ends well: the buttons open the results (stand-in actions here), and one that fails
# says why without closing the window.
$script:opened = [System.Collections.Generic.List[string]]::new()
$window = Show-NarrateProgressWindow -Progress (New-NarrateProgress -Choice (New-TuningChoice -Deck 'C:\decks\Contoso overview.pptx'))
$results = [ordered]@{
    'Play the Slide Show' = { $script:opened.Add('show') }
    'Show in folder'      = { throw 'Explorer is gone.' }
}
Complete-NarrateProgressWindow -Window $window -Message 'Ready to play: C:\out\c.narrated.pptx' -Actions $results
Assert-Equal @('Play the Slide Show', 'Show in folder') @($window.Actions.Text) 'window: a button per result, in order'
Assert-True (@($window.Actions | Where-Object { -not $_.Visible }).Count -eq 0 -and $window.Close.Enabled) 'window: the buttons shown, Close on'
$order = @($window.Buttons.Controls | Sort-Object { $_.Left } | ForEach-Object Text)
Assert-Equal @('Play the Slide Show', 'Show in folder', 'Close') $order 'window: the buttons left to right, Close last'
$window.Actions[0].PerformClick()
Assert-Equal @('show') @($script:opened) 'window: a button runs its action'
Assert-True ($window.Form.Visible) 'window: still open after a button'
$window.Actions[1].PerformClick()
Assert-True ($window.Status.Text -like 'Show in folder didn''t work: Explorer is gone.*' -and $window.Form.Visible) 'window: a failing button says why and the window stays'
Close-NarrateProgressWindow -Window $window

Remove-Item $WorkFolder -Recurse -Force
if ($failures) {
    Write-Host "$failures check(s) failed." -ForegroundColor Red
    exit 1
}
Write-Host 'All checks passed.'
