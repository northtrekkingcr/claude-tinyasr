# claude-tinyasr

[English](README.md)

Háblele a [Claude Code](https://code.claude.com) en vez de escribir. Presione **Alt+Z** (**Option+Z** en Mac), hable, presiónelo otra vez y el texto aparece en el prompt. Nada se envía hasta que presione Enter.

La voz se convierte en texto en su propia computadora con [TinyASR](https://github.com/dkaraush/tinyasr), un modelo pequeño de código abierto. El audio no se sube a ningún lado y cada grabación se borra después de transcribirla. El texto que usted envía le llega a Claude como cualquier cosa que escriba.

> Proyecto no oficial, sin relación con Anthropic ni con los autores de TinyASR.

## Requisitos

- **Linux con PipeWire**, una **Mac con chip de Apple** (M1 o posterior) y macOS 12 o posterior, o **Windows 10 u 11** (64 bits). No funciona en Mac con Intel.
- **Claude Code** en una terminal. Probado con la versión 2.1.358.
- **[uv](https://docs.astral.sh/uv/)**, o Python 3.11 a 3.14 con `venv`.
- En Linux, los comandos `pw-record` y `curl`. `pw-record` viene con PipeWire, en algunas distribuciones en un paquete aparte (`pipewire-bin` en Debian y Ubuntu, `pipewire-utils` en Fedora, `pipewire-tools` en openSUSE).

Probado en openSUSE Tumbleweed con Konsole, de KDE. La compatibilidad con Mac es nueva y todavía no se ha probado con un micrófono real. Si lo prueba en otro sistema, cuéntenos cómo le fue.

## Instalación

1. En Claude Code, ejecute:

   ```
   /plugin install tinyasr-dictate --marketplace crojasaragonez/claude-tinyasr
   ```

   Responda `y` para agregar el marketplace. Luego elija dónde instalarlo y su idioma de dictado (`es` para español).

2. Descargue TinyASR (unos 70 MB, más sus paquetes de Python). Solo se hace una vez:

   ```
   /dictate setup
   ```

3. Presione **Alt+Z** y hable. En Mac, la primera vez, permita que su terminal use el micrófono cuando macOS lo pregunte.

## Uso

| Acción | Cómo |
|---|---|
| Iniciar o detener la grabación | **Alt+Z** (**Option+Z** en Mac) o `/dictar` |
| Grabar en otro idioma por el resto de la sesión | `/dictar es`, `en`, `it` o `pt` |
| Cambiar el idioma predeterminado | la opción "Dictation language" en `/config` |
| Cambiar el atajo | la opción "Dictation shortcut" en `/config`: Alt con Z, X, Q, A o S |

`/dictate` y `/dictar` hacen lo mismo. Una grabación se detiene sola a los 10 minutos.

Hemos probado español e inglés. El italiano y el portugués vienen en el mismo modelo. Puede equivocarse con nombres de archivos, identificadores de código y frases que mezclan idiomas, así que lea el texto antes de enviarlo.

## Problemas

- **Alt+Z no hace nada:** puede que su terminal, su escritorio u otro programa ya use ese atajo. Elija otra letra en la opción "Dictation shortcut" en `/config` y reinicie Claude Code, o use `/dictar`.
- **"No llega sonido del micrófono" en Mac:** en Ajustes del Sistema → Privacidad y seguridad → Micrófono, permita su terminal y reiníciela.
- **"No llega sonido del micrófono" en Windows:** en Configuración → Privacidad y seguridad → Micrófono, active "Permitir que las aplicaciones de escritorio accedan al micrófono".
- **"The Python packages do not load" en Windows:** instale [Visual C++ Redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe) y ejecute `/dictate setup` otra vez.
- **"No se oyó nada":** revise que el micrófono correcto sea el predeterminado en la configuración de sonido.
- **"TinyASR no está instalado todavía":** ejecute `/dictate setup`.

## Desinstalar

```
/plugin uninstall tinyasr-dictate
```

Luego borre el modelo: `rm -r ~/.local/share/claude-tinyasr` (el mismo comando sirve en PowerShell)

## Cómo funciona

`hooks/register.ts` es un mod de Claude Code que escucha la tecla y escribe el texto en el prompt. `scripts/dictate.sh` graba con `pw-record` en Linux y con `scripts/record.py` en Mac, y `scripts/transcribe.py` ejecuta el modelo en el procesador. En Windows, `scripts/dictate.py` hace las dos cosas, con las funciones de micrófono del propio sistema. `scripts/setup.sh` descarga una revisión fija del modelo y verifica el SHA-256 de cada archivo; en Windows lo hace `scripts/setup.ps1` con la misma lista.

Para modificarlo, ejecute `claude --plugin-dir .` en esta carpeta. `claude plugin test .` corre las pruebas del mod, y `tests/e2e.sh <wav mono de 16 kHz> <idioma> <palabra que dice>` prueba los scripts y el modelo reales sin micrófono (`tests\e2e.ps1` en Windows).

## Créditos y licencias

El código de este repositorio tiene [licencia MIT](LICENSE). No incluye TinyASR; el instalador lo descarga de quienes lo publican, con sus propias licencias:

- [TinyASR](https://github.com/dkaraush/tinyasr), el modelo y la biblioteca originales: GPL-3.0 o posterior.
- [TinyASR para LiteRT](https://huggingface.co/litert-community/TinyASR), la versión que se usa aquí: publicada como Apache-2.0.
- [sounddevice](https://github.com/spatialaudio/python-sounddevice), para grabar en Mac: MIT.
