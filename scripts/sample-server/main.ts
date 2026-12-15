// A Stacks server with made-up books only, for trying the apps (simulators, Debug builds, screenshots) without
// touching anyone's real library. Debug and simulator builds of the app use it by default (app/project.yml).
// Each run starts from an empty database in .sample/ (gitignored), adds a few invented EPUBs with plain-colored
// covers, and serves them on http://127.0.0.1:8783. All network calls are refused: no Open Library lookups or
// covers, no People, so nothing leaves the machine.
// Usage: pnpm sample-server        (Ctrl-C stops it)

import { mkdirSync, rmSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { crc32, deflateSync } from 'node:zlib'
import { serve } from '@hono/node-server'
import { zipSync } from 'fflate'
import { Catalog } from '../../src/catalog/catalog.ts'
import { Enricher } from '../../src/enrich/enricher.ts'
import { addFile, type FilesDeps } from '../../src/files/addFile.ts'
import { addPaperBook } from '../../src/files/addPaper.ts'
import { BookEditor } from '../../src/library/editor.ts'
import { OpenLibraryClient } from '../../src/lookup/openLibrary.ts'
import { createApp } from '../../src/server/app.ts'
import type { Status } from '../../src/shared/title.ts'
import { Store } from '../../src/store/store.ts'

export const SAMPLE_PORT = 8783

interface SampleBook {
  title: string
  author: string
  year: number
  genre: string
  summary: string
  color: [number, number, number]
  status: Status
  rating?: number
  finished?: string
  tags: string[]
  /** On paper too ('too'), or only on paper, with no file ('only'). */
  paper?: 'too' | 'only'
}

const BOOKS: SampleBook[] = [
  {
    title: 'The Lantern Keeper',
    author: 'Mara Ellison',
    year: 2019,
    genre: 'Fantasy',
    summary: 'A lighthouse keeper finds the lamp answers back.',
    color: [38, 70, 83],
    status: 'doing',
    tags: ['cozy'],
  },
  {
    title: 'Salt and Static',
    author: 'Jonah Reyes',
    year: 2021,
    genre: 'Science fiction',
    summary: 'A radio operator on a drifting rig hears tomorrow’s weather.',
    color: [120, 52, 44],
    status: 'doing',
    tags: ['short'],
  },
  {
    title: 'A Field Guide to Small Hours',
    author: 'Ines Okafor',
    year: 2015,
    genre: 'Essays',
    summary: 'Short essays on what people do between midnight and dawn.',
    color: [64, 94, 58],
    status: 'want',
    tags: ['essays'],
  },
  {
    title: 'The Orchard Ledger',
    author: 'Theo Brandt',
    year: 2008,
    genre: 'Historical fiction',
    summary: 'Three generations keep one apple farm’s accounts.',
    color: [150, 112, 40],
    status: 'done',
    rating: 4,
    finished: '2026-03-14',
    tags: ['family'],
    paper: 'too',
  },
  {
    title: 'Paper Moons',
    author: 'Lucia Varga',
    year: 2023,
    genre: 'Poetry',
    summary: 'Poems about cities seen from their rooftops.',
    color: [72, 60, 110],
    status: 'done',
    rating: 5,
    finished: '2026-08-02',
    tags: ['poetry', 'short'],
  },
  {
    title: 'How Bridges Hold',
    author: 'Samir Haddad',
    year: 2012,
    genre: 'Nonfiction',
    summary: 'A friendly tour of arches, cables and the forces in between.',
    color: [90, 96, 104],
    status: 'want',
    tags: ['science'],
  },
  {
    title: 'The Quiet Cartographer',
    author: 'Hana Sato',
    year: 2017,
    genre: 'Mystery',
    summary: 'A mapmaker notices a street that was never there.',
    color: [30, 90, 110],
    status: 'dropped',
    tags: [],
  },
  {
    title: 'Winter Kitchen',
    author: 'Ola Nilsen',
    year: 2020,
    genre: 'Cooking',
    summary: 'Slow recipes for cold months.',
    color: [140, 70, 60],
    status: 'want',
    tags: ['cozy'],
  },
  {
    title: 'Ferns of the Northern Coast',
    author: 'Petra Lind',
    year: 2004,
    genre: 'Nature',
    summary: 'A field book of the ferns that grow where the fog sits longest.',
    color: [52, 84, 66],
    status: 'done',
    rating: 4,
    finished: '2025-11-20',
    tags: ['science'],
    paper: 'only',
  },
  {
    title: 'The Long Table',
    author: 'Rafael Okoye',
    year: 2018,
    genre: 'Memoir',
    summary: 'A family history told through forty years of Sunday dinners.',
    color: [128, 84, 50],
    status: 'want',
    tags: ['family'],
    paper: 'only',
  },
]

const PARAGRAPH =
  'The morning came in slowly, the way it does in places that are used to waiting. Somewhere below, a door opened ' +
  'and closed again, and the sound carried up the stairs and settled in the room like dust. There was time yet; ' +
  'there was always, it seemed, a little more time than anyone expected, and never quite enough to spend it well.'

/** A plain PNG of one color, `w`×`h`: the cover. */
function solidPng(w: number, h: number, [r, g, b]: [number, number, number]): Uint8Array {
  const chunk = (type: string, data: Buffer) => {
    const len = Buffer.alloc(4)
    len.writeUInt32BE(data.length)
    const body = Buffer.concat([Buffer.from(type, 'latin1'), data])
    const crc = Buffer.alloc(4)
    crc.writeUInt32BE(crc32(body))
    return Buffer.concat([len, body, crc])
  }
  const ihdr = Buffer.alloc(13)
  ihdr.writeUInt32BE(w, 0)
  ihdr.writeUInt32BE(h, 4)
  ihdr.set([8, 2, 0, 0, 0], 8)
  const row = Buffer.alloc(1 + w * 3)
  for (let x = 0; x < w; x++) row.set([r, g, b], 1 + x * 3)
  const raw = Buffer.concat(Array.from({ length: h }, () => row))
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ])
}

/** An EPUB 3 with a cover and a few chapters of filler text. */
export function sampleEpub(book: Pick<SampleBook, 'title' | 'author' | 'color'>, chapters = 4): Uint8Array {
  const enc = (s: string) => new TextEncoder().encode(s)
  const files: Record<string, Uint8Array | [Uint8Array, { level: 0 }]> = {
    mimetype: [enc('application/epub+zip'), { level: 0 }],
    'META-INF/container.xml': enc(
      '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">' +
        '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
    ),
    'OEBPS/cover.png': solidPng(400, 600, book.color),
  }
  const items = [
    '<item id="cover" href="cover.png" media-type="image/png" properties="cover-image"/>',
    '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>',
  ]
  const spine: string[] = []
  const nav: string[] = []
  for (let i = 1; i <= chapters; i++) {
    const body = Array.from({ length: 12 }, () => `<p>${PARAGRAPH}</p>`).join('')
    files[`OEBPS/ch${i}.xhtml`] = enc(
      `<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>Chapter ${i}</title></head>` +
        `<body><h1>Chapter ${i}</h1>${body}</body></html>`,
    )
    items.push(`<item id="ch${i}" href="ch${i}.xhtml" media-type="application/xhtml+xml"/>`)
    spine.push(`<itemref idref="ch${i}"/>`)
    nav.push(`<li><a href="ch${i}.xhtml">Chapter ${i}</a></li>`)
  }
  files['OEBPS/nav.xhtml'] = enc(
    '<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">' +
      `<head><title>Contents</title></head><body><nav epub:type="toc"><ol>${nav.join('')}</ol></nav></body></html>`,
  )
  files['OEBPS/content.opf'] = enc(
    '<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">' +
      `<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="uid">urn:sample:${encodeURIComponent(book.title)}</dc:identifier>` +
      `<dc:title>${book.title}</dc:title><dc:creator>${book.author}</dc:creator><dc:language>en</dc:language></metadata>` +
      `<manifest>${items.join('')}</manifest><spine>${spine.join('')}</spine></package>`,
  )
  return zipSync(files)
}

async function main(): Promise<void> {
  const dir = join(dirname(fileURLToPath(import.meta.url)), '../../.sample')
  rmSync(dir, { recursive: true, force: true })
  mkdirSync(dir, { recursive: true })

  const now = () => Date.now()
  const offline = async (url: string): Promise<Response> => {
    throw new Error(`sample server is offline: not fetching ${url}`)
  }
  const store = new Store(join(dir, 'stacks.db'))
  const catalog = new Catalog({ store })
  const editor = new BookEditor({ grimoire: catalog, store, now })
  const files: FilesDeps = { store, grimoire: catalog, home: join(dir, 'home'), fetch: offline, now }
  const enricher = new Enricher({ store, grimoire: catalog, lookup: new OpenLibraryClient({ fetch: offline }), files, now })

  for (const b of BOOKS) {
    // A paper-only book's "Open Library" cover is the sample's own color.
    const coverFetch = async () => new Response(new Uint8Array(solidPng(400, 600, b.color)), { status: 200 })
    const { bookId, pageTitle } =
      b.paper === 'only'
        ? await addPaperBook({ ...files, fetch: coverFetch }, { name: b.title, author: b.author, isbn: '9780000000002' })
        : await addFile(files, { bytes: sampleEpub(b), originalName: `${b.title}.epub` })
    if (b.paper === 'too') store.updateBook(bookId, { paper: true })
    const page = (await catalog.listTitles()).find((t) => t.pageTitle === pageTitle)
    if (page) await catalog.setFields(page.pageId, { author: b.author, year: String(b.year), genre: b.genre, summary: b.summary })
    await editor.setFields(bookId, { status: b.status, rating: b.rating ? String(b.rating) : null, finished: b.finished ?? null })
    if (b.tags.length) await editor.setTags(bookId, b.tags)
    store.updateBook(bookId, { lookupState: 'done' })
  }

  // No model call here: every "Just read" recap is the same made-up text.
  const recap = async () => 'A sample recap: the travellers reach the harbour at dusk and find the ferry gone. Their guide admits she has been here before.'
  const app = createApp({ grimoire: catalog, store, editor, files, enricher, now, recap })
  serve({ fetch: app.fetch, hostname: '127.0.0.1', port: SAMPLE_PORT })
  console.log(`sample-server: http://127.0.0.1:${SAMPLE_PORT} serving ${BOOKS.length} made-up books from .sample/ (Ctrl-C to stop)`)
}

if (import.meta.main) await main()
