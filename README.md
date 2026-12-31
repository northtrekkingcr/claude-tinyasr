# claude-tinyasr

[Español](README.es.md)

Talk to [Claude Code](https://code.claude.com) instead of typing. Press **Alt+Z** (**Option+Z** on a Mac), speak, press it again, and the text appears in your prompt. Nothing is sent until you press Enter.

Speech is turned into text on your own computer by [TinyASR](https://github.com/dkaraush/tinyasr), a small open-source model. Your audio is not uploaded, and each recording is deleted once it has been transcribed. The text you send goes to Claude like anything you type.

> Unofficial project, not affiliated with Anthropic or with the authors of TinyASR.

## Requirements

- **Linux with PipeWire**, a **Mac with an Apple chip** (M1 or later) and macOS 12 or later, or **Windows 10 or 11** (64-bit). Intel Macs are not supported.
- **Claude Code** in a terminal. Tested with version 2.1.358.
- **[uv](https://docs.astral.sh/uv/)**, or Python 3.11 to 3.14 with `venv`.
- On Linux, the commands `pw-record` and `curl`. `pw-record` comes with PipeWire, on some distributions in a separate package (`pipewire-bin` on Debian and Ubuntu, `pipewire-utils` on Fedora, `pipewire-tools` on openSUSE).

Tested on openSUSE Tumbleweed with KDE's Konsole. Mac support is new and has not been tried yet with a real microphone. Reports from other systems are welcome.

## Install

1. In Claude Code, run:

   ```
   /plugin install tinyasr-dictate --marketplace crojasaragonez/claude-tinyasr
   ```

   Answer `y` to add the marketplace, then choose where to install it and your dictation language.

2. Download TinyASR (about 70 MB, plus its Python packages). This is needed once:

   ```
   /dictate setup
   ```

3. Press **Alt+Z** and speak. On a Mac, the first time, allow your terminal to use the microphone when macOS asks.

## Use

| Action | How |
|---|---|
| Start or stop recording | **Alt+Z** (**Option+Z** on a Mac) or `/dictate` |
| Record in another language for the rest of the session | `/dictate es`, `en`, `it` or `pt` |
| Change the default language | the "Dictation language" option in `/config` |
| Change the shortcut | the "Dictation shortcut" option in `/config`: Alt with Z, X, Q, A or S |

`/dictar` works too. A recording stops by itself after 10 minutes.

English and Spanish are the languages we have tried. Italian and Portuguese come in the same model. Expect mistakes with file names, code identifiers and sentences that mix languages, so read the text before you send it.

## Problems

- **Alt+Z does nothing:** your terminal, desktop or another program may be using that shortcut. Choose another letter in the "Dictation shortcut" option in `/config` and restart Claude Code, or use `/dictate`.
- **"No sound from the microphone" on a Mac:** in System Settings → Privacy & Security → Microphone, allow your terminal app, then restart it.
- **"No sound from the microphone" on Windows:** in Settings → Privacy & security → Microphone, turn on "Let desktop apps access your microphone".
- **"The Python packages do not load" on Windows:** install the [Visual C++ Redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe) and run `/dictate setup` again.
- **"No speech heard":** check that the right microphone is the default one in your system's sound settings.
- **"TinyASR is not installed yet":** run `/dictate setup`.

## Uninstall

```
/plugin uninstall tinyasr-dictate
```

Then delete the model: `rm -r ~/.local/share/claude-tinyasr` (the same command works in PowerShell)

## How it works

`hooks/register.ts` is a Claude Code mod that listens for the key and writes the text in the prompt. `scripts/dictate.sh` records with `pw-record` on Linux and with `scripts/record.py` on a Mac, and `scripts/transcribe.py` runs the model on the CPU. On Windows, `scripts/dictate.py` does both, with the system's own microphone functions. `scripts/setup.sh` downloads a fixed revision of the model and checks each file's SHA-256; `scripts/setup.ps1` does it on Windows from the same list.

To work on it, run `claude --plugin-dir .` in this folder. `claude plugin test .` runs the tests of the mod, and `tests/e2e.sh <16 kHz mono wav> <language> <word it says>` runs the real scripts and model without a microphone (`tests\e2e.ps1` on Windows).

## Credits and licenses

The code in this repository is under the [MIT license](LICENSE). It does not include TinyASR; setup downloads it from its publishers, under their own licenses:

- [TinyASR](https://github.com/dkaraush/tinyasr), the original model and library: GPL-3.0-or-later.
- [TinyASR for LiteRT](https://huggingface.co/litert-community/TinyASR), the version used here: listed as Apache-2.0.
- [sounddevice](https://github.com/spatialaudio/python-sounddevice), used to record on a Mac: MIT.
