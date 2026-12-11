import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { makeEpubFolder } from '../../test/fixtures/makeEpub.ts'
import { zipEpubFolder } from '../epub/zip.ts'
import { createApp } from '../server/app.ts'
import type { Session } from '../shared/api.ts'
import { Store } from '../store/store.ts'
import { bookRow } from '../store/testRows.ts'
import { IMPORT_DEVICE } from '../sync/sync.ts'
import { buildRecapPrompt, RECAP_SYSTEM } from './anthropic.ts'
import { currentRecap, justReadPassage, MAX_PASSAGE, MIN_INTERVAL, makeRecap, type RecapPort, type RecapRequest, SHORT_PASSAGE } from './recap.ts'

// An invented book of four 2,500-character chapters: A's, B's, C's, D's (10,000 characters with separators).
const chapter = (ch: string) => `<p>${ch.repeat(2500)}</p>`
const CANNED = 'The lamplighter reaches the harbour and finds the ferry gone.'

let dir: string
let store: Store
let calls: RecapRequest[]
const stub: RecapPort = async (req) => {
  calls.push(req)
  return `  ${CANNED}\n`
}
const grimoire = { getTitle: async () => ({ name: 'The Glass Orchard', author: 'Wren Halloway' }) } as never

function epubBytes(): Uint8Array {
  const folder = makeEpubFolder(join(dir, 'src'))
  ;['A', 'B', 'C', 'D'].forEach((ch, i) => {
    writeFileSync(
      join(folder, 'OEBPS', `ch${i + 1}.xhtml`),
      `<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body>${chapter(ch)}</body></html>`,
    )
  })
  return zipEpubFolder(folder)
}

function session(over: Partial<Session> = {}): Session {
  return {
    sessionId: 's1',
    bookId: 'b1',
    device: 'iphone',
    startedAt: 1000,
    endedAt: 2000,
    activeSeconds: 600,
    startProgression: 0.25,
    endProgression: 0.5,
    pagesTurned: 10,
    ...over,
  }
}

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'stacks-recap-'))
  mkdirSync(join(dir, 'files'))
  store = new Store(':memory:')
  store.insertBook(bookRow())
  calls = []
  clock = 7
})
afterEach(() => {
  store.close()
  rmSync(dir, { recursive: true, force: true })
})

/** The sample EPUB as b1's file (the folder fixture lists ch1.xhtml and ch2.xhtml in its spine). */
function withEpub() {
  writeFileSync(join(dir, 'files', 'b1.epub'), epubBytes())
}

let clock = 7
const deps = (port: RecapPort | null = stub) => ({ store, grimoire, home: dir, now: () => clock, port: port ?? undefined })

describe('justReadPassage', () => {
  const text = 'x'.repeat(100_000)
  test('is the text between the two positions', () => {
    const t = `${'a'.repeat(5000)}${'b'.repeat(5000)}`
    expect(justReadPassage(t, 0.5, 1)).toBe('b'.repeat(5000))
  })
  test('keeps only the last MAX_PASSAGE characters, ending at the position', () => {
    const t = `${'a'.repeat(50_000)}${'b'.repeat(MAX_PASSAGE)}`
    expect(justReadPassage(t, 0, 1)).toBe('b'.repeat(MAX_PASSAGE))
  })
  test('a short or backwards span becomes the text just before the position', () => {
    expect(justReadPassage(text, 0.5, 0.5).length).toBe(SHORT_PASSAGE)
    expect(justReadPassage(text, 0.6, 0.4).length).toBe(SHORT_PASSAGE)
    expect(justReadPassage(text, 0.001, 0.002).length).toBe(200)
  })
  test('never reads past the end position', () => {
    const t = `${'a'.repeat(5000)}${'b'.repeat(5000)}`
    expect(justReadPassage(t, 0, 0.5)).not.toContain('b')
  })
})

describe('makeRecap', () => {
  test('sends the title, author and the just-read passage, stores the trimmed recap', async () => {
    withEpub()
    store.putSession(session())
    const recap = await makeRecap(deps(), 'b1')
    expect(recap).toEqual({ text: CANNED, sessionId: 's1', upTo: 0.5, createdAt: 7 })
    expect(calls).toHaveLength(1)
    expect(calls[0]?.title).toBe('The Glass Orchard')
    expect(calls[0]?.author).toBe('Wren Halloway')
    expect(currentRecap(store, 'b1')).toEqual(recap)
  })

  test('the same place is not sent again, even from a new session (open and close)', async () => {
    withEpub()
    store.putSession(session())
    await makeRecap(deps(), 'b1')
    clock += MIN_INTERVAL * 2
    await makeRecap(deps(), 'b1')
    store.putSession(session({ sessionId: 's2', startedAt: 3000, endedAt: 4000, startProgression: 0.5, endProgression: 0.503 }))
    expect((await makeRecap(deps(), 'b1'))?.sessionId).toBe('s1')
    expect(currentRecap(store, 'b1')?.sessionId).toBe('s1')
    expect(calls).toHaveLength(1)
  })

  test('a recap that ends past the reader (they went back) is not shown', async () => {
    withEpub()
    store.putSession(session())
    await makeRecap(deps(), 'b1')
    store.putSession(session({ sessionId: 's2', startedAt: 3000, endedAt: 4000, startProgression: 0.5, endProgression: 0.498 }))
    expect(currentRecap(store, 'b1')).toBeNull()
  })

  test('a real move forward gets a new recap, but at most one per book every MIN_INTERVAL', async () => {
    withEpub()
    store.putSession(session())
    await makeRecap(deps(), 'b1')
    store.putSession(session({ sessionId: 's2', startedAt: 3000, endedAt: 4000, startProgression: 0.5, endProgression: 0.75 }))
    clock += MIN_INTERVAL - 1
    expect(await makeRecap(deps(), 'b1')).toBeNull()
    expect(currentRecap(store, 'b1')).toBeNull()
    clock += 1
    expect((await makeRecap(deps(), 'b1'))?.sessionId).toBe('s2')
    expect(calls).toHaveLength(2)
  })

  test('nothing to recap: no session, Apple Books history only, a PDF, no key, no file', async () => {
    expect(await makeRecap(deps(), 'b1')).toBeNull()
    store.putSession(session({ device: IMPORT_DEVICE }))
    expect(await makeRecap(deps(), 'b1')).toBeNull()
    store.putSession(session({ sessionId: 's2' }))
    expect(await makeRecap(deps(), 'b1')).toBeNull() // no file on disk
    withEpub()
    expect(await makeRecap(deps(null), 'b1')).toBeNull()
    store.insertBook(bookRow({ bookId: 'b2', pageId: 'p2', format: 'pdf', fileSha256: 'sha2' }))
    writeFileSync(join(dir, 'files', 'b2.pdf'), '%PDF-1.4')
    store.putSession(session({ sessionId: 's3', bookId: 'b2' }))
    expect(await makeRecap(deps(), 'b2')).toBeNull()
    expect(calls).toEqual([])
  })

  test('a failed call stores nothing and throws', async () => {
    withEpub()
    store.putSession(session())
    const failing: RecapPort = async () => {
      throw new Error('down')
    }
    await expect(makeRecap(deps(failing), 'b1')).rejects.toThrow('down')
    expect(currentRecap(store, 'b1')).toBeNull()
  })
})

describe('/api/books/:id/recap', () => {
  const make = (port: RecapPort | undefined) =>
    createApp({ store, grimoire, files: { home: dir } as never, now: () => 7, recap: port, editor: {} as never, enricher: {} as never })

  test('POST writes it, GET answers it; null before', async () => {
    withEpub()
    store.putSession(session())
    const app = make(stub)
    expect(await (await app.request('/api/books/b1/recap')).json()).toEqual({ recap: null })
    const post = await app.request('/api/books/b1/recap', { method: 'POST' })
    expect(post.status).toBe(200)
    expect(await post.json()).toEqual({ recap: { text: CANNED, sessionId: 's1', upTo: 0.5, createdAt: 7 } })
    expect(((await (await app.request('/api/books/b1/recap')).json()) as { recap: { text: string } }).recap.text).toBe(CANNED)
  })

  test('502 without the error text when the call fails; 404 for a missing book', async () => {
    withEpub()
    store.putSession(session())
    const app = make(async () => {
      throw new Error('secret detail')
    })
    const res = await app.request('/api/books/b1/recap', { method: 'POST' })
    expect(res.status).toBe(502)
    expect(await res.json()).toEqual({ error: 'the recap could not be written' })
    expect((await app.request('/api/books/zzz/recap', { method: 'POST' })).status).toBe(404)
    expect((await app.request('/api/books/zzz/recap')).status).toBe(404)
  })
})

describe('the prompt', () => {
  test('names the book and wraps the passage; the rules forbid outside knowledge and invention', () => {
    const p = buildRecapPrompt({ title: 'The Glass Orchard', author: 'Wren Halloway', passage: 'She lit the lamp.' })
    expect(p).toContain('"The Glass Orchard" by Wren Halloway')
    expect(p).toContain('<passage>\nShe lit the lamp.\n</passage>')
    expect(buildRecapPrompt({ title: 'T', author: null, passage: 'p' })).toContain('The book is "T".')
    expect(RECAP_SYSTEM).toMatch(/ONLY the passage/)
    expect(RECAP_SYSTEM).toMatch(/Never invent/)
  })
})
