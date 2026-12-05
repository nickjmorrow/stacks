// Plain text of an EPUB, in reading order, for "People in this book".

import { readSpine } from '../epub/spine.ts'
import { readZipEntry } from '../epub/zip.ts'

const NAMED: Record<string, string> = {
  amp: '&',
  lt: '<',
  gt: '>',
  quot: '"',
  apos: "'",
  nbsp: ' ',
  mdash: '—',
  ndash: '–',
  hellip: '…',
  lsquo: '‘',
  rsquo: '’',
  ldquo: '“',
  rdquo: '”',
}

function decodeEntities(s: string): string {
  return s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (m, e: string) => {
    if (e[0] === '#') {
      const code = e[1] === 'x' || e[1] === 'X' ? Number.parseInt(e.slice(2), 16) : Number.parseInt(e.slice(1), 10)
      return Number.isFinite(code) && code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : m
    }
    return NAMED[e.toLowerCase()] ?? m
  })
}

/** One (X)HTML document as plain text: scripts, styles and tags dropped, entities decoded, whitespace collapsed. */
export function htmlToText(html: string): string {
  const stripped = html
    .replace(/<!--[\s\S]*?-->/g, ' ')
    .replace(/<(script|style)\b[\s\S]*?<\/\1\s*>/gi, ' ')
    .replace(/<\/?(p|div|br|h[1-6]|li|tr|blockquote|section|article)\b[^>]*>/gi, '\n')
    .replace(/<[^>]*>/g, ' ')
  return decodeEntities(stripped)
    .replace(/[ \t\f\v ]+/g, ' ')
    .replace(/\s*\n\s*/g, '\n')
    .trim()
}

/** The book's whole text, spine documents in order, or '' when it can't be read. */
export function epubText(bytes: Uint8Array): string {
  const parts: string[] = []
  for (const path of readSpine(bytes)) {
    const entry = readZipEntry(bytes, path)
    if (!entry) continue
    const text = htmlToText(Buffer.from(entry).toString('utf8'))
    if (text) parts.push(text)
  }
  return parts.join('\n\n')
}
