# Downloads TinyASR (about 70 MB) and its Python packages to
# ~\.local\share\claude-tinyasr. Needs no administrator. Running it again is safe.
# Under PowerShell 7 this variable points to modules that 5.1 cannot load.
$env:PSModulePath = "$PSHOME\Modules"
$ErrorActionPreference = 'Stop'

function Fail([string]$Message) {
  [Console]::Error.WriteLine($Message)
  exit 1
}

# Not under AppData: the Python of the Microsoft Store sees a private copy of it.
$share = if ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { "$env:USERPROFILE\.local\share" }
$data = "$share\claude-tinyasr"
$python = "$data\venv\Scripts\python.exe"
$packages = 'numpy>=2,<3', 'ai-edge-litert==2.5.0', 'sounddevice==0.5.6'

# The revision and checksums live in setup.sh, so that there is one list to review.
$list = [IO.File]::ReadAllText("$PSScriptRoot\setup.sh")
$revision = [regex]::Match($list, '(?m)^revision=([0-9a-f]{40})\r?$').Groups[1].Value
$files = [regex]::Matches($list, '(?m)^([0-9a-f]{64})  (\S+)\r?$')
if (-not $revision -or $files.Count -ne 6) { Fail 'The list of files in setup.sh could not be read.' }
$base = "https://huggingface.co/litert-community/TinyASR/resolve/$revision"

function Test-Sum([string]$Sum, [string]$File) {
  (Test-Path -LiteralPath $File) -and (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -eq $Sum
}

if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) {
  Fail 'curl.exe is missing. It comes with Windows 10 version 1803 and later.'
}

[void][IO.Directory]::CreateDirectory("$data\en-es-it-pt")
if (Test-Path -LiteralPath "$data\.ready") { Remove-Item -LiteralPath "$data\.ready" -Force }

if (Get-Command uv.exe -ErrorAction SilentlyContinue) {
  uv.exe venv -q --allow-existing --python 3.12 "$data\venv"
  if ($LASTEXITCODE -ne 0) { Fail 'uv could not create the Python environment.' }
  uv.exe pip install -q --python $python $packages
  if ($LASTEXITCODE -ne 0) { Fail 'uv could not install the Python packages.' }
} else {
  $check = 'import sys; sys.exit(not ((3, 11) <= sys.version_info[:2] <= (3, 14) and sys.maxsize > 2**32))'
  $found = $null
  foreach ($try in @('py.exe', '-3.12'), @('py.exe', '-3.13'), @('py.exe', '-3.14'), @('py.exe', '-3.11'), @('python.exe')) {
    $exe, $version = $try
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { continue }
    # cmd hides what the launcher says about versions that are not installed.
    cmd.exe /d /c "$exe $version -c `"$check`" >nul 2>nul"
    if ($LASTEXITCODE -eq 0) { $found = $try; break }
  }
  if (-not $found) { Fail 'Python 3.11 to 3.14 (64-bit) is needed, or uv (https://docs.astral.sh/uv/).' }
  $exe, $version = $found
  $arguments = @($version | Where-Object { $_ }) + @('-m', 'venv', "$data\venv")
  & $exe $arguments
  if ($LASTEXITCODE -ne 0) { Fail 'Python could not create its environment.' }
  & $python -m pip install -q --disable-pip-version-check $packages
  if ($LASTEXITCODE -ne 0) { Fail 'pip could not install the Python packages.' }
}

foreach ($entry in $files) {
  $sum = $entry.Groups[1].Value
  $file = $entry.Groups[2].Value
  $target = "$data\$($file.Replace('/', '\'))"
  if (Test-Sum $sum $target) { continue }
  Write-Output "Downloading $file"
  curl.exe -fsSL --retry 3 -o "$target.part" "$base/$file"
  if ($LASTEXITCODE -ne 0) { Fail "Could not download $file" }
  if (-not (Test-Sum $sum "$target.part")) {
    Remove-Item -LiteralPath "$target.part" -Force
    Fail "Checksum mismatch: $file"
  }
  Move-Item -LiteralPath "$target.part" -Destination $target -Force
}

& $python -c 'import numpy, ai_edge_litert.interpreter, sounddevice'
if ($LASTEXITCODE -ne 0) {
  Fail 'The Python packages do not load. If a DLL is missing, install the Visual C++ Redistributable: https://aka.ms/vs/17/release/vc_redist.x64.exe'
}
[IO.File]::WriteAllText("$data\.ready", '')
Write-Output "TinyASR is ready in $data"
