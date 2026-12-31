# Records the microphone and prints what was said. Windows (PowerShell 5.1).
#   dictate.ps1 record <es|en|it|pt>   records until `stop`, then prints the text
#   dictate.ps1 stop                   ends the recording under way
# Same exit codes as dictate.sh.
param([string]$Action, [string]$Language = 'en')
# Under PowerShell 7 this variable points to modules that 5.1 cannot load.
$env:PSModulePath = "$PSHOME\Modules"
$ErrorActionPreference = 'Stop'

$share = if ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { "$env:USERPROFILE\.local\share" }
$data = "$share\claude-tinyasr"
$maxSeconds = 600

if ($Action -eq 'stop') {
  # record.py owns this event for as long as the microphone is open.
  try {
    $stop = [Threading.EventWaitHandle]::OpenExisting('Local\claude-tinyasr-stop')
    [void]$stop.Set()
  } catch [Threading.WaitHandleCannotBeOpenedException] { }
  exit 0
}
if ($Action -ne 'record' -or $Language -notin 'es', 'en', 'it', 'pt') {
  [Console]::Error.WriteLine('usage: dictate.ps1 record <language> | stop')
  exit 2
}
if (-not (Test-Path -LiteralPath "$data\.ready")) { exit 3 }

# Not `& python`: PowerShell would read its output in the console's old code page.
function Start-Python([string]$Arguments, [bool]$Read) {
  $info = New-Object Diagnostics.ProcessStartInfo "$data\venv\Scripts\python.exe", "-I -X utf8 $Arguments"
  $info.UseShellExecute = $false
  if ($Read) {
    $info.RedirectStandardOutput = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
  }
  [Diagnostics.Process]::Start($info)
}

$temp = [IO.Path]::GetTempPath()
# Recordings left by a run that was killed; newer ones may be in use.
Get-ChildItem -LiteralPath $temp -Directory -Filter 'claude-tinyasr.*' -ErrorAction SilentlyContinue |
  Where-Object { $_.LastWriteTime -lt (Get-Date).AddMinutes(-15) } |
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

$folder = Join-Path $temp ('claude-tinyasr.' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($folder)
$wav = "$folder\voice.wav"
$code = 1
try {
  # With this script's pid, the microphone closes even if the script is killed.
  $recorder = Start-Python "`"$PSScriptRoot\record.py`" `"$wav`" $maxSeconds $PID" $false
  $recorder.WaitForExit()
  $code = $recorder.ExitCode

  if ($code -eq 0) {
    $model = Start-Python "`"$PSScriptRoot\transcribe.py`" `"$data`" `"$wav`" $Language" $true
    $text = $model.StandardOutput.ReadToEnd().Trim()
    $model.WaitForExit()
    if ($model.ExitCode -ne 0) { $code = 1 }
    elseif (-not $text) { $code = 4 }
    else {
      $bytes = [Text.Encoding]::UTF8.GetBytes("$text`n")
      $out = [Console]::OpenStandardOutput()
      $out.Write($bytes, 0, $bytes.Length)
      $out.Flush()
    }
  }
} finally {
  Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
}
exit $code
