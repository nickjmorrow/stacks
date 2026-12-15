// "Just read": two or three sentences on what the reader just read, for the home-screen widget, written by Claude from
// the text of the book's latest reading session and nothing else. One recap is kept per book, tied to that session;
// the app asks for a new one when a book is closed, and the widget shows only the stored text.

import { existsSync, readFileSync } from 'node:fs'
import { filePath } from '../files/addFile.ts'
import { NotFoundError } from '../grimoire/grimoire.ts'
import type { GrimoirePort } from '../library/editor.ts'
import { epubText } from '../people/text.ts'
import type { Session } from '../shared/api.ts'
import type { Store, StoredRecap } from '../store/store.ts'
import { IMPORT_DEVICE } from '../sync/sync.ts'

/** What Claude is given: the book's name and author and the passage just read, ending where the reader stopped. */
export interface RecapRequest {
  title: string
  author: string | null
  passage: string
}
/** The Claude call, injectable so tests never reach the network. */
export type RecapPort = (req: RecapRequest) => Promise<string>

export interface Recap {
  text: string
  sessionId: string
  /** Where in the book the recap ends (0–1). */
  upTo: number
  createdAt: number
}

/** At most this much of the passage is sent: its last part, which ends where the reader is. */
export const MAX_PASSAGE = 40_000
/** A passage shorter than this (a quick look, a jump back) is replaced by the text just before the reader's position. */
export const MIN_PASSAGE = 1_500
export const SHORT_PASSAGE = 4_000
/** A session that ends within this of the stored recap's end (about a chapter's few pages) is still described by it:
 *  opening and closing a book, or reading a page or two, spends no call. */
export const SAME_PLACE = 0.005
/** At most one call per book in this long, however often the book is closed. */
export const MIN_INTERVAL = 10 * 60 * 1000

/** The text between two positions (fractions of the whole book), trimmed to the last MAX_PASSAGE characters. */
export function justReadPassage(text: string, start: number, end: number): string {
  const at = (p: number) => Math.round(text.length * Math.min(1, Math.max(0, p)))
  const stop = at(end)
  let from = Math.min(at(start), stop)
  if (stop - from < MIN_PASSAGE) from = Math.max(0, stop - SHORT_PASSAGE)
  from = Math.max(from, stop - MAX_PASSAGE)
  return text.slice(from, stop).trim()
}

const toRecap = (r: StoredRecap): Recap => ({ text: r.text, sessionId: r.sessionId, upTo: r.endProgression, createdAt: r.createdAt })

/** True when the stored recap ends at or a little before where this session (the latest) ends, whichever session it was
 *  written from. One that ends past the reader (they went back) is never reused: it could tell what they haven't read. */
function covers(stored: StoredRecap, session: Session): boolean {
  const behind = session.endProgression - stored.endProgression
  return behind >= -1e-9 && behind <= SAME_PLACE
}

/** The stored recap when it is about the book's latest session; null otherwise (the widget then shows its usual content). */
export function currentRecap(store: Store, bookId: string): Recap | null {
  const session = store.latestSession(bookId, IMPORT_DEVICE)
  const stored = store.getRecap(bookId)
  return session && stored && covers(stored, session) ? toRecap(stored) : null
}

export interface RecapDeps {
  store: Store
  grimoire: GrimoirePort
  home: string
  now: () => number
  port: RecapPort | undefined
}

/**
 * Writes the recap of the book's latest session if the stored one isn't about it, and returns it. Null when there is
 * nothing to recap: no session, a PDF, no readable text or no key. A failed call throws (the app keeps the old content).
 */
export async function makeRecap(deps: RecapDeps, bookId: string): Promise<Recap | null> {
  const { store } = deps
  const book = store.getBook(bookId)
  if (!book) throw new NotFoundError(`no book ${bookId}`)
  const session = store.latestSession(bookId, IMPORT_DEVICE)
  if (!session) return null
  const stored = store.getRecap(bookId)
  if (stored && covers(stored, session)) return toRecap(stored)
  // Written less than MIN_INTERVAL ago for another place: no new call yet; the widget shows its usual content.
  if (stored && deps.now() - stored.createdAt < MIN_INTERVAL) return null
  if (book.format !== 'epub' || !deps.port) return null
  const path = filePath(deps.home, book)
  if (!existsSync(path)) return null

  const passage = justReadPassage(epubText(readFileSync(path)), session.startProgression, session.endProgression)
  if (!passage) return null
  const title = await deps.grimoire.getTitle(book.pageId)
  const text = (await deps.port({ title: title?.name ?? book.originalName ?? '', author: title?.author ?? null, passage })).trim()
  if (!text) return null
  const recap: StoredRecap = { sessionId: session.sessionId, endProgression: session.endProgression, text, createdAt: deps.now() }
  store.putRecap(bookId, recap)
  return toRecap(recap)
}
