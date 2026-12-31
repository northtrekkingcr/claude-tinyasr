import type { EngineInterface, Register } from 'claude-code'

const LANGUAGES = ['es', 'en', 'it', 'pt'] as const
type Language = (typeof LANGUAGES)[number]

const english = {
  opening: 'Opening the microphone…',
  recording: '● Recording · Alt+{key} or /dictate to finish',
  noSound: 'No sound from the microphone. On a Mac: System Settings → Privacy & Security → Microphone, allow your terminal and restart it',
  noSoundWindows: 'No sound from the microphone. In Settings → Privacy & security → Microphone, let desktop apps use it',
  transcribing: 'Transcribing…',
  silence: 'No speech heard',
  busy: 'Another session is already recording',
  notReady: 'TinyASR is not installed yet: run /dictate setup',
  installing: 'Installing TinyASR (about 70 MB)…',
  installed: 'TinyASR is ready. Press Alt+{key} and speak.',
  failed: 'Dictation failed',
  usage: 'Usage: /dictate [es|en|it|pt|setup]',
}
const spanish: typeof english = {
  opening: 'Abriendo el micrófono…',
  recording: '● Grabando · Alt+{key} o /dictate para terminar',
  noSound: 'No llega sonido del micrófono. En Mac: Ajustes del Sistema → Privacidad y seguridad → Micrófono, permita su terminal y reiníciela',
  noSoundWindows: 'No llega sonido del micrófono. En Configuración → Privacidad y seguridad → Micrófono, permita que las aplicaciones de escritorio lo usen',
  transcribing: 'Transcribiendo…',
  silence: 'No se oyó nada',
  busy: 'Otra sesión ya está grabando',
  notReady: 'TinyASR no está instalado todavía: use /dictate setup',
  installing: 'Instalando TinyASR (unos 70 MB)…',
  installed: 'TinyASR está listo. Presione Alt+{key} y hable.',
  failed: 'Falló el dictado',
  usage: 'Uso: /dictate [es|en|it|pt|setup]',
}

let language: Language = 'en'
// `starting` ignores a second press until the microphone is open.
let phase: 'idle' | 'starting' | 'recording' | 'transcribing' | 'installing' = 'idle'

// What Option and the letter type on a Mac whose terminal does not send Option as Meta.
const SHORTCUTS = { z: 'Ω', x: '≈', q: 'œ', a: 'å', s: 'ß' } as const
type Shortcut = keyof typeof SHORTCUTS

let shortcut: Shortcut = 'z'
let isMac = false
// On Windows, the Python that setup installs; elsewhere empty.
let python = ''

const words = () => (language === 'es' ? spanish : english)
// Not bash on Windows: there it can be the one of WSL, another system.
const dictate = ($: EngineInterface, ...args: string[]) =>
  python
    ? [python, '-I', '-X', 'utf8', `${$.plugin.root}/scripts/dictate.py`, ...args]
    : ['bash', `${$.plugin.root}/scripts/dictate.sh`, ...args]
const setup = ($: EngineInterface) =>
  python
    ? [
        'powershell.exe', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
        '-File', `${$.plugin.root}/scripts/setup.ps1`,
      ]
    : ['bash', `${$.plugin.root}/scripts/setup.sh`]
const withKey = (text: string) => text.replace('{key}', shortcut.toUpperCase())
const toShortcut = (value: unknown) =>
  (Object.keys(SHORTCUTS) as Shortcut[]).find(one => one === value)
const toLanguage = (value: unknown) => LANGUAGES.find(one => one === value)

// Lives until the second press ends the recording and the text arrives.
const record = async ($: EngineInterface) => {
  phase = 'starting'
  $.ui.status(words().opening)
  let text = ''
  let problem = ''

  try {
    if (python && !(await $.fs.exists(python))) {
      $.ui.toast(words().notReady)
      return
    }
    const child = $.process.spawn({ argv: dictate($, 'record', language) })
    let step = await child.next()
    for (; !step.done; step = await child.next()) {
      const piece = step.value
      if (piece.stream === 'stdout') text += piece.text
      else if (phase === 'starting' && piece.text.includes('recording')) {
        phase = 'recording'
        $.ui.status(`${withKey(words().recording)} (${language})`)
      } else problem += piece.text
    }

    const code = step.value?.code
    if (code === 3) $.ui.toast(words().notReady)
    else if (code === 4) $.ui.toast(words().silence)
    else if (code === 5) $.ui.toast(words().busy)
    else if (code === 6) $.ui.toast(python ? words().noSoundWindows : words().noSound, { timeoutMs: 12_000 })
    else if (code !== 0) $.ui.toast(`${words().failed}: ${problem.trim().slice(-300)}`)
    else {
      const { isFilled } = await $.prompt.fill({ text: `${text.trim()} `, mode: 'insert' })
      // A dialog was open: show the text rather than lose it.
      if (!isFilled) $.ui.log(text.trim())
    }
  } catch (error) {
    $.ui.toast(`${words().failed}: ${String(error)}`)
  } finally {
    phase = 'idle'
    $.ui.status(undefined)
  }
}

const stop = async ($: EngineInterface) => {
  phase = 'transcribing'
  $.ui.status(words().transcribing)
  let problem = ''
  try {
    const { exitCode, stderr } = await $.process.run(dictate($, 'stop'))
    if (exitCode !== 0) problem = stderr.trim().slice(-300) || `exit code ${exitCode}`
  } catch (error) {
    problem = String(error)
  }
  if (!problem) return
  $.ui.toast(`${words().failed}: ${problem}`)
  // Still recording: let the user try again.
  if (phase === 'transcribing') {
    phase = 'recording'
    $.ui.status(`${withKey(words().recording)} (${language})`)
  }
}

const toggle = ($: EngineInterface) => {
  if (phase === 'idle') void record($)
  else if (phase === 'recording') void stop($)
}

const install = async ($: EngineInterface) => {
  phase = 'installing'
  $.ui.status(words().installing)
  try {
    const { exitCode, stderr } = await $.process.run(setup($), { timeoutMs: 600_000 })
    return exitCode === 0 ? withKey(words().installed) : `${words().failed}: ${stderr.trim().slice(-600)}`
  } catch (error) {
    return `${words().failed}: ${String(error)}`
  } finally {
    phase = 'idle'
    $.ui.status(undefined)
  }
}

export const register: Register = (on, options) => {
  language = toLanguage(options.language) ?? 'en'
  shortcut = toShortcut(options.shortcut) ?? 'z'

  on('session.start', async ($, e, next) => {
    const { platform } = await $.session.info()
    isMac = platform === 'macos'
    if (platform === 'windows') {
      const share = (await $.env.get('XDG_DATA_HOME')) || `${await $.env.get('USERPROFILE')}/.local/share`
      python = `${share}/claude-tinyasr/venv/Scripts/python.exe`
    }
    await $.command.register({
      name: 'dictate',
      aliases: ['dictar'],
      description: withKey('Dictate with TinyASR, on this computer (also Alt+{key})'),
      argumentHint: '[es|en|it|pt|setup]',
      immediate: true,
      isTerminalOnly: true,
    })

    return next(e)
  })

  on('command.run', { command: 'dictate' }, async ($, e) => {
    const wanted = e.args.trim()

    if (wanted === 'setup') return phase === 'idle' ? { text: await install($) } : {}
    if (wanted !== '') {
      const chosen = toLanguage(wanted)
      if (!chosen) return { text: words().usage }
      if (phase === 'idle') language = chosen
    }
    toggle($)

    return {}
  })

  // Answers at once: a key waits 50 ms at most, so the work runs on its own.
  on('ui.key', { component: 'Prompt', key: shortcut, meta: true }, $ => {
    toggle($)

    return {}
  })

  on('ui.key', { component: 'Prompt', key: SHORTCUTS[shortcut] }, ($, e, next) => {
    if (!isMac) return next(e)
    toggle($)

    return {}
  })
}
