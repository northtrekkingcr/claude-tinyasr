# temp: real waveIn against a virtual cable, new against old
$env:XDG_DATA_HOME = "$pwd\data"
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\setup.ps1
$py = "$pwd\data\claude-tinyasr\venv\Scripts\python.exe"
& $py -m pip install -q sounddevice==0.5.6
& $py -c "import sounddevice as s; print(s.query_devices())"
git worktree add -q old 0d8e2f6
function Run($Name, $File, $RecordArgs, $StopArgs) {
  $info = New-Object Diagnostics.ProcessStartInfo $File, $RecordArgs
  $info.UseShellExecute = $false; $info.CreateNoWindow = $true
  $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
  $watch = [Diagnostics.Stopwatch]::StartNew()
  $job = [Diagnostics.Process]::Start($info)
  $line = $job.StandardError.ReadLine()
  $open = $watch.ElapsedMilliseconds
  if ($line -eq 'recording') { $player = New-Object Media.SoundPlayer "$pwd\speech.wav"; $player.PlaySync(); Start-Sleep -Milliseconds 300 }
  $watch.Restart()
  Start-Process $File $StopArgs -Wait -WindowStyle Hidden
  $rest = $job.StandardError.ReadToEndAsync()
  $text = $job.StandardOutput.ReadToEnd(); $job.WaitForExit()
  Write-Host "MIC $Name open=${open}ms after=$($watch.ElapsedMilliseconds)ms exit=$($job.ExitCode) first='$line' text='$($text.Trim())' $($rest.Result)"
}
$ps = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$pwd\old\scripts\dictate.ps1`""
$new = "-I -X utf8 `"$pwd\scripts\dictate.py`""
1..3 | ForEach-Object {
  Run 'old' 'powershell.exe' "$ps record en" "$ps stop"
  Run 'new' $py "$new record en" "$new stop"
}
exit 0
