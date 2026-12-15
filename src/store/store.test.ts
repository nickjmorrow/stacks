import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { Store } from './store.ts'
import { bookRow } from './testRows.ts'

let store: Store
beforeEach(() => {
  store = new Store(':memory:')
})
afterEach(() => store.close())

test('insert then getBook round-trips every field', () => {
  store.insertBook(bookRow())
  expect(store.getBook('b1')).toEqual(bookRow())
})

test('a book with nulls round-trips', () => {
  const row = bookRow({ isbn: null, publisher: null, language: null, pageCount: null, olWork: null, olEdition: null, appleBooksId: null, cover: 'generated' })
  store.insertBook(row)
  expect(store.getBook('b1')).toEqual(row)
})

test('bookBySha, bookByPage and bookByAppleBooksId find the row', () => {
  store.insertBook(bookRow())
  expect(store.bookBySha('sha1')?.bookId).toBe('b1')
  expect(store.bookByPage('p1')?.bookId).toBe('b1')
  expect(store.bookByAppleBooksId('AB1')?.bookId).toBe('b1')
  expect(store.getBook('nope')).toBeNull()
})

test('inserting a second book with the same sha throws', () => {
  store.insertBook(bookRow())
  expect(() => store.insertBook(bookRow({ bookId: 'b2', pageId: 'p2' }))).toThrow()
})

test('updateBook changes only the given fields and raises the cursor', () => {
  store.insertBook(bookRow())
  const before = store.currentCursor()
  store.updateBook('b1', { lookupState: 'done', olWork: 'OL9W' })
  expect(store.getBook('b1')).toEqual(bookRow({ lookupState: 'done', olWork: 'OL9W' }))
  expect(store.currentCursor()).toBeGreaterThan(before)
})

test('listBooks lists every book', () => {
  store.insertBook(bookRow())
  store.insertBook(bookRow({ bookId: 'b2', pageId: 'p2', fileSha256: 'sha2' }))
  expect(
    store
      .listBooks()
      .map((b) => b.bookId)
      .sort(),
  ).toEqual(['b1', 'b2'])
})

test('a file-backed store survives close and reopen', () => {
  const dir = mkdtempSync(join(tmpdir(), 'stacks-store-'))
  try {
    const path = join(dir, 'nested', 'stacks.db')
    const s1 = new Store(path)
    s1.insertBook(bookRow())
    s1.close()
    const s2 = new Store(path)
    expect(s2.getBook('b1')).toEqual(bookRow())
    s2.close()
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
})

test('a version 1 database (file required, no paper flag) is rebuilt with its books kept', () => {
  const dir = mkdtempSync(join(tmpdir(), 'stacks-v1-'))
  const path = join(dir, 'v1.db')
  const old = new DatabaseSync(path)
  old.exec(`CREATE TABLE books (book_id TEXT PRIMARY KEY, page_id TEXT NOT NULL UNIQUE, format TEXT NOT NULL,
    file_sha256 TEXT NOT NULL UNIQUE, file_size INTEGER NOT NULL, original_name TEXT NOT NULL, isbn TEXT, publisher TEXT,
    language TEXT, page_count INTEGER, ol_work TEXT, ol_edition TEXT, cover TEXT NOT NULL, apple_books_id TEXT,
    added_at INTEGER NOT NULL, lookup_state TEXT NOT NULL, lookup_tried_at INTEGER, seq INTEGER NOT NULL)`)
  old.exec(`INSERT INTO books VALUES ('b1', 'p1', 'epub', 'sha1', 10, 'Dune.epub', NULL, NULL, NULL, NULL, NULL, NULL, 'embedded', NULL, 5, 'done', NULL, 3)`)
  old.close()
  const store = new Store(path)
  expect(store.getBook('b1')).toMatchObject({ format: 'epub', fileSha256: 'sha1', paper: false })
  store.insertBook(bookRow({ bookId: 'b2', pageId: 'p2', format: null, fileSha256: null, fileSize: null, originalName: null, paper: true }))
  store.insertBook(bookRow({ bookId: 'b3', pageId: 'p3', format: null, fileSha256: null, fileSize: null, originalName: null, paper: true }))
  expect(store.listBooks().map((b) => [b.bookId, b.paper])).toEqual([
    ['b1', false],
    ['b2', true],
    ['b3', true],
  ])
  store.close()
  // Opening it again changes nothing.
  const again = new Store(path)
  expect(again.listBooks()).toHaveLength(3)
  again.close()
  rmSync(dir, { recursive: true, force: true })
})
