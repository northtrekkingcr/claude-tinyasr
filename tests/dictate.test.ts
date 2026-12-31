import { expect, test } from 'claude-code/testing'
import type { On } from 'claude-code'

// Stands for the engine: a recording that says `text` and ends with `code`.
const engine = (on: On, text: string, code: number) => {
  const seen = { argv: [] as (readonly string[])[], fills: [] as string[], toasts: [] as string[] }
  let end = () => {}
  const ended = new Promise<void>(resolve => { end = resolve })

  on('process.spawn', async function* (_, e) {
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

const press = (key: string) => ({ component: 'Prompt', key, meta: true }) as never

test('the shortcut comes from the options', { options: { shortcut: 'x' } }, async ($, on) => {
  const { seen, ended } = engine(on, 'Hello.\n', 0)
  await $.ui.key(press('x'))
  await ended
  expect(seen.argv).toEqual([['record', 'en']])
})

test('the old shortcut is free when another is chosen', { options: { shortcut: 'x' } }, async ($, on) => {
  const { seen } = engine(on, 'Hello.\n', 0)
  on('ui.key', () => ({}) as never)
  await $.ui.key(press('z'))
  expect(seen.argv).toEqual([])
})
