import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { makeEpubFolder } from '../../test/fixtures/makeEpub.ts'
import { zipEpubFolder } from '../epub/zip.ts'
import { FakeGrimoire, title } from '../library/fakeGrimoire.ts'
import { Store } from '../store/store.ts'
import { bookRow } from '../store/testRows.ts'
import { addFile, type FilesDeps } from './addFile.ts'
import { addPaperBook } from './addPaper.ts'

let home: string
let store: Store
let g: FakeGrimoire
let deps: FilesDeps
let added: string[]
const offline = async (): Promise<Response> => new Response('', { status: 404 })

beforeEach(() => {
  home = mkdtempSync(join(tmpdir(), 'stacks-paper-'))
  store = new Store(':memory:')
  g = new FakeGrimoire()
  added = []
  deps = { store, grimoire: g, home, fetch: offline, now: () => 1000, onAdded: (id) => added.push(id) }
})
afterEach(() => {
  store.close()
  rmSync(home, { recursive: true, force: true })
})

test('a new paper book gets a catalog entry and a book with no file, and a lookup', async () => {
  const res = await addPaperBook(deps, { name: 'The Lantern Keeper', author: 'Ada Reyes', year: 2011 })
  expect(res).toMatchObject({ created: true, hasFile: false, pageTitle: 'The Lantern Keeper (2011)' })
  const row = store.getBook(res.bookId)!
  expect(row).toMatchObject({ format: null, fileSha256: null, fileSize: null, paper: true, cover: 'generated', lookupState: 'pending' })
  expect(g.titles.get(row.pageId)).toMatchObject({ author: 'Ada Reyes', status: 'want' })
  expect(added).toEqual([res.bookId])
})

test('a book that already has a file gets the paper flag: one book, not two', async () => {
  store.insertBook(bookRow({ bookId: 'b1', pageId: 'p1' }))
  g.titles.set('p1', title({ pageId: 'p1', pageTitle: 'Tidewater: A Novel (2004)', author: 'Ada Reyes' }))
  const res = await addPaperBook(deps, { name: 'Tidewater', author: 'A. Reyes' })
  expect(res).toEqual({ bookId: 'b1', created: false, hasFile: true, pageTitle: 'Tidewater: A Novel (2004)' })
  expect(store.listBooks()).toHaveLength(1)
  expect(store.getBook('b1')!.paper).toBe(true)
  expect(added).toEqual([])
})

test('recording the same paper book twice makes one book', async () => {
  const a = await addPaperBook(deps, { name: 'Field Notes on Rain', author: 'Ola Brandt' })
  const b = await addPaperBook(deps, { name: 'Field Notes on Rain', author: 'Ola Brandt' })
  expect(b).toMatchObject({ bookId: a.bookId, created: false, hasFile: false })
  expect(store.listBooks()).toHaveLength(1)
  expect(g.titles.size).toBe(1)
})

test('a catalog entry with no book yet is reused, and a different author makes a separate book', async () => {
  g.titles.set('p7', title({ pageId: 'p7', pageTitle: 'Harbor Lights', author: 'Ola Brandt', status: 'done' }))
  const res = await addPaperBook(deps, { name: 'Harbor Lights', author: 'Ola Brandt' })
  expect(store.getBook(res.bookId)!.pageId).toBe('p7')
  const other = await addPaperBook(deps, { name: 'Harbor Lights', author: 'Wen Castillo' })
  expect(store.getBook(other.bookId)!.pageId).not.toBe('p7')
})

test('an ISBN with an Open Library cover saves it', async () => {
  deps.fetch = async () => new Response(new Uint8Array(readFileSync(new URL('../../test/fixtures/cover.jpg', import.meta.url))), { status: 200 })
  const res = await addPaperBook(deps, { name: 'Quiet Engines', isbn: '9780000000002' })
  expect(store.getBook(res.bookId)).toMatchObject({ cover: 'openlibrary', isbn: '9780000000002' })
  expect(existsSync(join(home, 'covers', `${res.bookId}.jpg`))).toBe(true)
})

test('adding the file of a paper-only book gives that book its file, keeping the paper flag', async () => {
  const paper = await addPaperBook(deps, { name: 'Quiet Engines', author: 'Wen Castillo' })
  const bytes = zipEpubFolder(makeEpubFolder(join(home, 'src.epub'), { title: 'Quiet Engines', author: 'Wen Castillo' }))
  const res = await addFile(deps, { bytes, originalName: 'Quiet Engines.epub' })
  expect(res.bookId).toBe(paper.bookId)
  expect(store.listBooks()).toHaveLength(1)
  expect(store.getBook(paper.bookId)).toMatchObject({ format: 'epub', paper: true, originalName: 'Quiet Engines.epub' })
  expect(existsSync(join(home, 'files', `${paper.bookId}.epub`))).toBe(true)
})
