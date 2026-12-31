import { expect, test } from 'claude-code/testing'
import type { On } from 'claude-code'

// Stands for the engine: a recording that says `text` and ends with `code`.
const engine = (on: On, text: string, code: number, isSpawned = true) => {
  const seen = { argv: [] as (readonly string[])[], fills: [] as string[], toasts: [] as string[] }
  let end = () => {}
  const ended = new Promise<void>(resolve => { end = resolve })

  if (isSpawned) on('process.spawn', async function* (_, e) {
    seen.argv.push(e.argv.slice(2))
    if (text) yield { stream: 'stdout' as const, text }
    return { value: { code, signal: null } }
  })
  on('prompt.fill', (_, e) => {
    seen.fills.push(`${e.mode}:${e.text}`)
    return { isFilled: true, text: e.text, cursor: e.text.length } as never
  })
  on('ui.toast', (_, e) => {
    seen.toasts.push(String((e as { text?: string }).text))
    return { value: undefined } as never
  })
  // The status line is cleared last.
  on('ui.status', (_, e) => {
    if ((e as { text?: string }).text === undefined) end()
    return { value: undefined } as never
  })

  return { seen, ended }
}

const dictate = (args: string) => ({ command: 'dictate', args }) as never

test('the text goes in at the cursor and is not sent', async ($, on) => {
  const { seen, ended } = engine(on, 'Hola, ñandú.\n', 0)
  await $.command.run(dictate('es'))
  await ended
  expect(seen.argv).toEqual([['record', 'es']])
  expect(seen.fills).toEqual(['insert:Hola, ñandú. '])
  expect(seen.toasts).toEqual([])
})

test('the language comes from the options', { options: { language: 'pt' } }, async ($, on) => {
  const { seen, ended } = engine(on, 'Olá.\n', 0)
  await $.command.run(dictate(''))
  await ended
  expect(seen.argv).toEqual([['record', 'pt']])
})

test('without TinyASR it says how to install it', async ($, on) => {
  const { seen, ended } = engine(on, '', 3)
  await $.command.run(dictate('en'))
  await ended
  expect(seen.fills).toEqual([])
  expect(seen.toasts[0]).toContain('/dictate setup')
})

test('silence writes nothing', async ($, on) => {
  const { seen, ended } = engine(on, '', 4)
  await $.command.run(dictate('en'))
  await ended
  expect(seen.fills).toEqual([])
  expect(seen.toasts).toEqual(['No speech heard'])
})

test('an unknown language records nothing', async ($, on) => {
  const { seen } = engine(on, '', 0)
  const { text } = await $.command.run(dictate('xx'))
  expect(text).toContain('/dictate')
  expect(seen.argv).toEqual([])
})

test('a microphone without permission says where to allow it', async ($, on) => {
  const { seen, ended } = engine(on, '', 6)
  await $.command.run(dictate('en'))
  await ended
  expect(seen.toasts[0]).toContain('Microphone')
})

test('the shortcut comes from the options', { options: { shortcut: 'x' } }, async ($, on) => {
  on('ui.status', () => ({ value: undefined }) as never)
  on('process.run', () => ({ value: { exitCode: 0, stdout: '', stderr: '' } }) as never)
  const { text } = await $.command.run(dictate('setup'))
  expect(text).toContain('Alt+X')
})

// What the mod asks for when it starts on Windows, with or without TinyASR installed.
const windows = (on: On, isInstalled: boolean) => {
  on('session.start', () => ({ cwd: '/work' }) as never)
  on('session.info', () => ({ value: { platform: 'windows' } }) as never)
  on('command.register', () => ({ value: undefined }) as never)
  on('env.get', (_, e) => ({ value: e.name === 'USERPROFILE' ? 'C:/Users/ana' : undefined }) as never)
  on('fs.exists', () => ({ value: isInstalled }) as never)
}
const start = { surface: 'terminal', isInteractive: true, cwd: '/work' } as never

test('on Windows it records without a shell', async ($, on) => {
  const { seen, ended } = engine(on, 'Hola.\n', 0)
  windows(on, true)
  await $.session.start(start)
  await $.command.run(dictate('es'))
  await ended
  const argv = seen.argv[0] ?? []
  expect(argv.slice(-2)).toEqual(['record', 'es'])
  expect(argv[argv.length - 3]).toContain('scripts/dictate.py')
  expect(seen.fills).toEqual(['insert:Hola. '])
})

test('on Windows without TinyASR it says how to install it', async ($, on) => {
  const { seen, ended } = engine(on, '', 0)
  windows(on, false)
  await $.session.start(start)
  await $.command.run(dictate('es'))
  await ended
  expect(seen.argv).toEqual([])
  expect(seen.toasts[0]).toContain('/dictate setup')
})

test('the second /dictate ends the recording', async ($, on) => {
  const { seen, ended } = engine(on, '', 0, false)
  const runs: string[] = []
  let finish = () => {}
  const finished = new Promise<void>(resolve => { finish = resolve })
  let open = () => {}
  const opened = new Promise<void>(resolve => { open = resolve })
  on('process.spawn', async function* () {
    yield { stream: 'stderr' as const, text: 'recording\n' }
    open()
    await finished
    yield { stream: 'stdout' as const, text: 'Hello.\n' }
    return { value: { code: 0, signal: null } }
  })
  on('process.run', (_, e) => {
    runs.push(e.argv[e.argv.length - 1] ?? '')
    finish()
    return { value: { exitCode: 0, stdout: '', stderr: '' } } as never
  })
  await $.command.run(dictate('en'))
  await opened
  await $.command.run(dictate(''))
  await ended
  expect(runs).toEqual(['stop'])
  expect(seen.fills).toEqual(['insert:Hello. '])
})
