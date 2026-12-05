// "People in this book": a short list of the people in a book as of the reader's position, written by Claude from the
// book's text up to that point only. Lists are cached per 5% of the book; a new one is an update of the nearest lower one.

import { existsSync, readFileSync } from 'node:fs'
import { epubText } from './text.ts'
import { filePath } from '../files/addFile.ts'
import { NotFoundError } from '../grimoire/grimoire.ts'
import type { Store } from '../store/store.ts'

export interface Person {
  name: string
  role: string
  summary: string
}
export interface PeopleResult {
  people: Person[]
  upTo: number
}

/** What Claude is asked: write the list for `text`, starting from `previous` when the text is only the new passage. */
export interface PeopleRequest {
  text: string
  previous: Person[] | null
}
/** The Claude call, injectable so tests never reach the network. */
export type PeoplePort = (req: PeopleRequest) => Promise<Person[]>

/** An error with the HTTP status the server answers. */
export class PeopleError extends Error {
  override name = 'PeopleError'
  readonly status: 422 | 502 | 503
  constructor(status: 422 | 502 | 503, message: string) {
    super(message)
    this.status = status
  }
}

export const BUCKET_STEP = 0.05
export const MAX_CHARS = 3_500_000

/** Rounds a position down to the nearest 5%, as whole percent (0, 5, ... 100). */
export function bucketPercent(upTo: number): number {
  const clamped = Math.min(1, Math.max(0, upTo))
  return Math.floor(clamped * 20 + 1e-9) * 5
}

export interface PeopleDeps {
  store: Store
  home: string
  now: () => number
  port: PeoplePort | undefined
}

const at = (text: string, percent: number) => Math.floor((text.length * percent) / 100)

export async function peopleFor(deps: PeopleDeps, bookId: string, upTo: number): Promise<PeopleResult> {
  const { store } = deps
  const book = store.getBook(bookId)
  if (!book) throw new NotFoundError(`no book ${bookId}`)
  const path = filePath(deps.home, book)
  if (!existsSync(path)) throw new NotFoundError(`the file for ${bookId} is missing`)
  if (book.format !== 'epub') throw new PeopleError(422, 'People works only on EPUBs for now, not PDFs')
  const bucket = bucketPercent(upTo)
  const result = (people: Person[]): PeopleResult => ({ people, upTo: bucket / 100 })
  if (upTo < 0.01) return { people: [], upTo: 0 }

  const cached = store.getPeople(bookId, bucket)
  if (cached) return result(JSON.parse(cached) as Person[])

  const text = epubText(readFileSync(path))
  if (!text) throw new PeopleError(422, 'this book has no readable text')
  const end = at(text, bucket)
  const lower = store.nearestPeopleBelow(bookId, bucket)
  const previous = lower ? (JSON.parse(lower.peopleJson) as Person[]) : null
  const passage = lower ? text.slice(at(text, lower.bucket), end) : text.slice(0, end)
  if (passage.length > MAX_CHARS) throw new PeopleError(422, 'this book is too long for People')
  if (!deps.port) throw new PeopleError(503, 'People needs an Anthropic API key on the server')

  // Nothing new to read since the cached list: it still holds.
  const people = previous && passage.trim() === '' ? previous : await deps.port({ text: passage, previous })
  store.putPeople(bookId, bucket, JSON.stringify(people), deps.now())
  return result(people)
}
