# Runs the real setup, recording scripts and model over a WAV file, with a
# stand-in for the microphone: tests\e2e.ps1 <16 kHz mono wav> <language> <word it says>
param([string]$Wav, [string]$Language, [string]$Word)
$root = Split-Path $PSScriptRoot
$work = Join-Path ([IO.Path]::GetTempPath()) ('tinyasr e2e ' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
Copy-Item "$root\scripts" $work -Recurse
$dictate = "$work\scripts\dictate.py"
$python = (Get-Command python.exe).Source
$env:XDG_DATA_HOME = "$work\none"
$env:E2E_WAV = (Resolve-Path $Wav).Path
$script:failed = 0

function Check($Name, $Got, $Wanted) {
  if ("$Got" -eq "$Wanted") { Write-Host "ok   $Name" }
  else { Write-Host "FAIL ${Name}: got '$Got', wanted '$Wanted'"; $script:failed = 1 }
}
# With pipes for its output, as in Claude Code.
function Start-Program([string]$File, [string]$Arguments) {
  $info = New-Object Diagnostics.ProcessStartInfo $File, $Arguments
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $info.StandardOutputEncoding = [Text.Encoding]::UTF8
  [Diagnostics.Process]::Start($info)
}
# The same command as hooks/register.ts.
function Start-Dictate([string]$Arguments) {
  Start-Program $python "-I -X utf8 `"$dictate`" $Arguments"
}
function Start-Recording { # returns once the microphone is open
  $job = Start-Dictate "record $Language"
  $line = $job.StandardError.ReadLine()
  Check 'opens the microphone' $line 'recording'
  Start-Sleep -Milliseconds 500
  $job
}
function Stop-Recording($Job) {
  (Start-Dictate 'stop').WaitForExit()
  $errors = $Job.StandardError.ReadToEndAsync()
  $text = $Job.StandardOutput.ReadToEnd()
  $Job.WaitForExit()
  Write-Host $text $errors.Result
  $text
}
function Get-Recorders {
  @(Get-CimInstance Win32_Process -Filter "Name = 'python.exe'" |
    Where-Object { $_.CommandLine -like '*dictate.py*record*' }).Count
}

try {
  $job = Start-Dictate "record $Language"
  $job.WaitForExit(); Check 'says it is not set up' $job.ExitCode 3

  # A space and an accent, as in many user names.
  $env:XDG_DATA_HOME = "$work\Jos$([char]0xE9) data"
  $setup = Start-Program 'powershell.exe' "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$root\scripts\setup.ps1`""
  $errors = $setup.StandardError.ReadToEndAsync()
  Write-Host $setup.StandardOutput.ReadToEnd() $errors.Result
  $setup.WaitForExit(); Check 'installs' $setup.ExitCode 0
  if ($setup.ExitCode -ne 0) { exit 1 }

  $python = "$env:XDG_DATA_HOME\claude-tinyasr\venv\Scripts\python.exe"

  # Plays the file in place of the microphone.
  [IO.File]::WriteAllText("$work\scripts\microphone.py", @'
import ctypes, os, wave
class Microphone:
    def __init__(self):
        kernel = ctypes.WinDLL("kernel32")
        kernel.CreateEventW.restype = ctypes.c_void_p
        self.filled = kernel.CreateEventW(None, False, True, None)
        with wave.open(os.environ["E2E_WAV"]) as w:
            self.sound = w.readframes(w.getnframes())
        if os.environ.get("E2E_MUTE"):
            self.sound = bytes(len(self.sound))
    def read(self):
        sound, self.sound = self.sound, b""
        return sound
    close = read
'@)

  $job = Start-Recording
  $second = Start-Dictate "record $Language"
  $second.WaitForExit(); Check 'refuses a second recording' $second.ExitCode 5
  $text = Stop-Recording $job
  Check 'ends well' $job.ExitCode 0
  Check "hears '$Word'" ($text -match $Word) $true

  $env:E2E_MUTE = '1'
  $job = Start-Recording
  [void](Stop-Recording $job)
  Check 'notices a microphone without permission' $job.ExitCode 6
  $env:E2E_MUTE = $null

  $job = Start-Recording
  Check 'is recording' ((Get-Recorders) -gt 0) $true
  $job.Kill(); Start-Sleep -Seconds 2
  Check 'closes the microphone when killed' (Get-Recorders) 0

  # What closing the terminal does: Claude Code goes, the script stays.
  $command = "& '$python' -I -X utf8 '$dictate' record $Language"
  $job = Start-Program 'powershell.exe' "-NoProfile -Command `"$command`""
  Check 'opens the microphone' $job.StandardError.ReadLine() 'recording'
  Check 'is recording' ((Get-Recorders) -gt 0) $true
  $job.Kill(); Start-Sleep -Seconds 2
  Check 'closes the microphone when Claude Code is closed' (Get-Recorders) 0

  # Accents must survive the way from Python to Claude Code.
  $module = "$env:XDG_DATA_HOME\claude-tinyasr\tinyasr.py"
  Move-Item $module "$module.real"
  [IO.File]::WriteAllText($module, @'
def read_wav(path):
    return path
class TinyAsr:
    def __init__(self, folder):
        pass
    def transcribe(self, sound, language):
        return [("\u00bfD\u00f3nde est\u00e1 el \u00f1and\u00fa?",)]
'@)
  $job = Start-Recording
  $text = Stop-Recording $job
  $wanted = -join [char[]](0xBF, 0x44, 0xF3) + 'nde est' + [char]0xE1 + ' el ' + [char]0xF1 + 'and' + [char]0xFA + '?'
  Check 'keeps the accents' ($text.Trim() -ceq $wanted) $true

  $left = @(Get-ChildItem ([IO.Path]::GetTempPath()) -Directory -Filter 'claude-tinyasr.*').Count
  Check 'leaves only the recording of the run that was killed' $left 1
} finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
exit $script:failed
