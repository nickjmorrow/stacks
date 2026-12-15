// Recording a book the owner has on paper. A book Stacks already has (with a file or not) gets the paper
// flag: one book, not two. Otherwise it becomes a book with no file, linked to its catalog entry (found by
// title and author, or created), with a cover from Open Library when the ISBN has one. The usual lookup then
// fills author, year, genre and summary where they are blank.

import { randomUUID } from 'node:crypto'
import { fetchOpenLibraryCover, saveCover } from '../covers/covers.ts'
import { mainTitle, sharesAuthor } from '../shared/sameWork.ts'
import type { Title } from '../shared/title.ts'
import type { BookRow } from '../store/store.ts'
import type { PaperBookInput } from '../server/validate.ts'
import { coverPath, type FilesDeps } from './addFile.ts'

export interface PaperResult {
  bookId: string
  /** A new book row was made (false: an existing book got the paper flag, or already had it). */
  created: boolean
  /** The book has a file in Stacks. */
  hasFile: boolean
  pageTitle: string
}

/** The catalog entry for this title: same main title and, when both have one, a shared author. */
export function findPaperPage(titles: Title[], input: Pick<PaperBookInput, 'name' | 'author'>, hasBook: (pageId: string) => boolean): Title | null {
  const key = mainTitle(input.name)
  const same = titles.filter((t) => mainTitle(t.name) === key && (!input.author || !t.author || sharesAuthor(t.author, input.author)))
  if (same.length <= 1) return same[0] ?? null
  // Several entries share the title: prefer one that is already a book in Stacks, then one whose author matches.
  return same.find((t) => hasBook(t.pageId)) ?? same.find((t) => input.author && sharesAuthor(t.author, input.author)) ?? null
}

export async function addPaperBook(deps: FilesDeps, input: PaperBookInput): Promise<PaperResult> {
  const { store, grimoire } = deps
  const titles = await grimoire.listTitles()
  let page = findPaperPage(titles, input, (id) => store.bookByPage(id) !== null)
  const row = page && store.bookByPage(page.pageId)
  if (page && row) {
    if (!row.paper) store.updateBook(row.bookId, { paper: true })
    if (input.isbn && !row.isbn) store.updateBook(row.bookId, { isbn: input.isbn })
    return { bookId: row.bookId, created: false, hasFile: row.format !== null, pageTitle: page.pageTitle }
  }
  if (!page) {
    const name = (await grimoire.pageKind(input.name)) === 'none' ? input.name : `${input.name} (book)`
    page = await grimoire.createTitle({
      name,
      ...(input.year ? { year: input.year } : {}),
      type: 'book',
      fields: input.author ? { author: input.author } : {},
      tags: [],
    })
  }

  const bookId = randomUUID()
  const book: BookRow = {
    bookId,
    pageId: page.pageId,
    format: null,
    fileSha256: null,
    fileSize: null,
    originalName: null,
    isbn: input.isbn ?? null,
    publisher: null,
    language: null,
    pageCount: null,
    olWork: null,
    olEdition: null,
    cover: 'generated',
    appleBooksId: null,
    addedAt: deps.now(),
    lookupState: 'pending',
    lookupTriedAt: null,
    paper: true,
  }
  store.insertBook(book)
  if (input.isbn) {
    const bytes = await fetchOpenLibraryCover(input.isbn, deps.fetch)
    if (bytes) {
      try {
        await saveCover(bytes, coverPath(deps.home, bookId))
        store.updateBook(bookId, { cover: 'openlibrary' })
      } catch {
        // keep the generated cover
      }
    }
  }
  deps.onAdded?.(bookId)
  return { bookId, created: true, hasFile: false, pageTitle: page.pageTitle }
}
