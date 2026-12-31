#!/bin/bash
# Downloads TinyASR (about 70 MB) and its Python packages to
# ~/.local/share/claude-tinyasr. Needs no root. Running it again is safe.
set -euo pipefail

data="${XDG_DATA_HOME:-$HOME/.local/share}/claude-tinyasr"
# A fixed revision and checksums: what was reviewed is what gets installed.
revision=dc4ea5388985b4335f64f1c86c63b624afdabdad
base="https://huggingface.co/litert-community/TinyASR/resolve/$revision"
checksums='
94d5ab19c301143c14e6f30486362fcdd3b59f465bccebd14e91aba981de7bfd  tinyasr.py
8edc03b48f0fdb81c55e684ee3da07612b4cdecc0eaef9d9ad96cb0935dfbe0f  en-es-it-pt/config.json
e71f01b17e552203e44eaa8b8959f402e415a3001447e6a7dc099bdb629a4a45  en-es-it-pt/decoder.tflite
4ac44abf51b50e966f98dbcdd689498cdd48de4ecfd1f4888d44c5a4c7cbd5c1  en-es-it-pt/encoder_int4.tflite
a9a1fd7c5406ff8c72683b4d3cabf8ccea0c0bdf1928711a708dd262e1b1cda8  en-es-it-pt/joiner.tflite
c11aaa64c5576ddd6435a56c0cba8dc53fd495e5761d79af9d8ae7b7e6a7e2d1  en-es-it-pt/tokens.json
'

packages=("numpy>=2,<3" "ai-edge-litert==2.5.0")
case "$(uname -s)" in
  Linux) needed="pw-record curl setpriv timeout sha256sum" ;;
  Darwin)
    # TinyASR's runtime has no packages for Intel Macs.
    [ "$(uname -m)" = arm64 ] || { echo "A Mac with an Apple chip is needed." >&2; exit 1; }
    needed="curl shasum"
    packages+=("sounddevice==0.5.6") # also in setup.ps1
    ;;
  *) echo "Only Linux and macOS are supported." >&2; exit 1 ;;
esac

matches() { # <sha256> <file>
  if command -v sha256sum >/dev/null; then echo "$1  $2" | sha256sum --check --status 2>/dev/null
  else echo "$1  $2" | shasum -a 256 --check --status 2>/dev/null; fi
}

missing=()
for command in $needed; do
  command -v "$command" >/dev/null || missing+=("$command")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "Missing commands: ${missing[*]}. See Requirements in the README." >&2
  exit 1
fi

mkdir -p "$data/en-es-it-pt"
cd "$data"
rm -f .ready

if command -v uv >/dev/null; then
  uv venv -q --allow-existing --python 3.12 venv
  uv pip install -q --python venv/bin/python "${packages[@]}"
else
  python3 -c 'import sys; sys.exit(not (3, 11) <= sys.version_info[:2] <= (3, 14))' ||
    { echo "Python 3.11 to 3.14 is needed, or uv (https://docs.astral.sh/uv/)." >&2; exit 1; }
  python3 -m venv venv
  venv/bin/python -m pip install -q "${packages[@]}"
fi

while read -r sum file; do
  [ -n "$file" ] || continue
  matches "$sum" "$file" && continue
  echo "Downloading $file"
  curl -fsSL --retry 3 -o "$file.part" "$base/$file"
  matches "$sum" "$file.part" ||
    { rm -f "$file.part"; echo "Checksum mismatch: $file" >&2; exit 1; }
  mv "$file.part" "$file"
done <<< "$checksums"

venv/bin/python -c 'import numpy, ai_edge_litert.interpreter'
[ "$(uname -s)" != Darwin ] || venv/bin/python -c 'import sounddevice'
touch .ready
echo "TinyASR is ready in $data"
