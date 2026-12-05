import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { makeEpubFolder } from '../../test/fixtures/makeEpub.ts'
import { zipEpubFolder } from '../epub/zip.ts'
import { NotFoundError } from '../grimoire/grimoire.ts'
import { createApp } from '../server/app.ts'
import { Store } from '../store/store.ts'
import { bookRow } from '../store/testRows.ts'
import { anthropicPeople, buildPrompt, resolveApiKey } from './anthropic.ts'
import { bucketPercent, PeopleError, peopleFor, type PeoplePort, type PeopleRequest, type Person } from './people.ts'
import { epubText, htmlToText } from './text.ts'

// Two invented chapters of 1000 characters each: a run of A's, then a run of B's.
const CH1 = '<p>' + 'A'.repeat(1000) + '</p>'
const CH2 = '<p>' + 'B'.repeat(1000) + '</p>'

let dir: string
let store: Store
let calls: PeopleRequest[]
const MIRA: Person = { name: 'Mira', role: 'the lamplighter', summary: 'Lights the lamps of the harbour town.' }
const fake: PeoplePort = async (req) => {
  calls.push(req)
  return [MIRA]
}

function epubBytes(): Uint8Array {
  const folder = makeEpubFolder(join(dir, 'src'))
  writeFileSync(join(folder, 'OEBPS', 'ch1.xhtml'), `<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body>${CH1}</body></html>`)
  writeFileSync(join(folder, 'OEBPS', 'ch2.xhtml'), `<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body>${CH2}</body></html>`)
  return zipEpubFolder(folder)
}

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'stacks-people-'))
  mkdirSync(join(dir, 'files'))
  writeFileSync(join(dir, 'files', 'b1.epub'), epubBytes())
  store = new Store(':memory:')
  store.insertBook(bookRow())
  calls = []
})
afterEach(() => {
  store.close()
  rmSync(dir, { recursive: true, force: true })
})

const deps = (port: PeoplePort | null = fake) => ({ store, home: dir, now: () => 5, port: port ?? undefined })

describe('bucketPercent', () => {
  test('rounds down to 5%', () => {
    expect(bucketPercent(0.37)).toBe(35)
    expect(bucketPercent(0.05)).toBe(5)
    expect(bucketPercent(0.15)).toBe(15)
    expect(bucketPercent(0.7)).toBe(70)
    expect(bucketPercent(0.999)).toBe(95)
    expect(bucketPercent(1)).toBe(100)
    expect(bucketPercent(0.04)).toBe(0)
  })
})

describe('text', () => {
  test('htmlToText drops tags, scripts and styles, decodes entities', () => {
    expect(htmlToText('<style>p{}</style><p>Tom &amp; Jerry&#39;s &#x41;</p><script>x()</script><p>Next</p>')).toBe("Tom & Jerry's A\nNext")
  })
  test('epubText joins the spine documents in order', () => {
    const text = epubText(epubBytes())
    expect(text).toBe(`${'A'.repeat(1000)}\n\n${'B'.repeat(1000)}`)
  })
})

describe('peopleFor', () => {
  test('under 1% answers empty without calling', async () => {
    expect(await peopleFor(deps(), 'b1', 0.005)).toEqual({ people: [], upTo: 0 })
    expect(calls).toEqual([])
  })

  test('sends the prefix up to the bucket and answers the bucketed position', async () => {
    const res = await peopleFor(deps(), 'b1', 0.5)
    expect(res).toEqual({ people: [MIRA], upTo: 0.5 })
    expect(calls).toHaveLength(1)
    expect(calls[0]?.previous).toBeNull()
    expect(calls[0]?.text).toBe(`${'A'.repeat(1000)}\n`) // half of the 2002-character book: chapter one and its separator
    expect(calls[0]?.text.includes('B')).toBe(false)
  })

  test('a second ask in the same bucket is served from the cache', async () => {
    await peopleFor(deps(), 'b1', 0.52)
    const again = await peopleFor(deps(), 'b1', 0.54)
    expect(again.upTo).toBe(0.5)
    expect(calls).toHaveLength(1)
  })

  test('a later bucket sends only the new passage and the previous list', async () => {
    await peopleFor(deps(), 'b1', 0.25)
    await peopleFor(deps(), 'b1', 0.75)
    expect(calls).toHaveLength(2)
    const second = calls[1]!
    expect(second.previous).toEqual([MIRA])
    const total = 2002
    expect(second.text).toBe(`${'A'.repeat(1000)}\n\n${'B'.repeat(1000)}`.slice(Math.floor(total * 0.25), Math.floor(total * 0.75)))
    expect(buildPrompt(second)).toContain('Mira')
    expect(buildPrompt(second)).toContain('new_passage')
  })

  test('503 without a port; 422 for a PDF; 404 for a missing book', async () => {
    await expect(peopleFor(deps(null), 'b1', 0.5)).rejects.toMatchObject({ status: 503, message: 'People needs an Anthropic API key on the server' })
    store.insertBook(bookRow({ bookId: 'b2', pageId: 'p2', format: 'pdf', fileSha256: 'sha2' }))
    writeFileSync(join(dir, 'files', 'b2.pdf'), '%PDF-1.4')
    await expect(peopleFor(deps(), 'b2', 0.5)).rejects.toMatchObject({ status: 422 })
    await expect(peopleFor(deps(), 'nope', 0.5)).rejects.toBeInstanceOf(NotFoundError)
    store.insertBook(bookRow({ bookId: 'b3', pageId: 'p3', fileSha256: 'sha3' }))
    await expect(peopleFor(deps(), 'b3', 0.5)).rejects.toBeInstanceOf(NotFoundError) // no file on disk
  })
})

describe('GET /api/books/:id/people', () => {
  const make = (port: PeoplePort | null) =>
    createApp({
      store,
      files: { home: dir } as never,
      now: () => 5,
      people: port ?? undefined,
      grimoire: {} as never,
      editor: {} as never,
      enricher: {} as never,
    })

  test('answers the contract', async () => {
    const res = await make(fake).request('/api/books/b1/people?upTo=0.5')
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual({ people: [MIRA], upTo: 0.5 })
  })
  test('503 with the key message, 404, 400', async () => {
    const app = make(null)
    const r503 = await app.request('/api/books/b1/people?upTo=0.5')
    expect(r503.status).toBe(503)
    expect(await r503.json()).toEqual({ error: 'People needs an Anthropic API key on the server' })
    expect((await app.request('/api/books/zzz/people?upTo=0.5')).status).toBe(404)
    expect((await app.request('/api/books/b1/people?upTo=2')).status).toBe(400)
  })
  test('422 for a PDF and 502 when the call fails', async () => {
    store.insertBook(bookRow({ bookId: 'b2', pageId: 'p2', format: 'pdf', fileSha256: 'sha2' }))
    writeFileSync(join(dir, 'files', 'b2.pdf'), '%PDF-1.4')
    const res = await make(fake).request('/api/books/b2/people?upTo=0.5')
    expect(res.status).toBe(422)
    expect(((await res.json()) as { error: string }).error).toMatch(/EPUB/)
    const failing = make(async () => {
      throw new PeopleError(502, 'the Anthropic API failed: down')
    })
    expect((await failing.request('/api/books/b1/people?upTo=0.5')).status).toBe(502)
  })
})

describe('the Anthropic adapter', () => {
  test('no key file and no env var: 503 before any client is made', async () => {
    const port = anthropicPeople({ keyFile: join(dir, 'missing'), env: {}, model: 'm' })
    await expect(port({ text: 'x', previous: null })).rejects.toMatchObject({ status: 503 })
  })
  test('the key file wins over the environment and is trimmed', () => {
    const file = join(dir, 'key')
    writeFileSync(file, '  test-key-from-file \n')
    expect(resolveApiKey(file, { ANTHROPIC_API_KEY: 'test-key-from-env' })).toBe('test-key-from-file')
    expect(resolveApiKey(join(dir, 'missing'), { ANTHROPIC_API_KEY: 'test-key-from-env' })).toBe('test-key-from-env')
    expect(resolveApiKey(join(dir, 'missing'), {})).toBeNull()
  })
})
