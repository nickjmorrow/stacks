import { spawnSync } from 'node:child_process'
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

/** Runs a copy of ops/backup.sh in a scratch folder (no .env there), on made-up books and a made-up database. */
function setup(name = 'stacks-backup-') {
  const root = mkdtempSync(join(tmpdir(), name))
  mkdirSync(join(root, 'repo/ops'), { recursive: true })
  copyFileSync(join(import.meta.dirname, 'backup.sh'), join(root, 'repo/ops/backup.sh'))
  const src = join(root, 'Stacks')
  mkdirSync(join(src, 'files'), { recursive: true })
  mkdirSync(join(src, 'covers'), { recursive: true })
  writeFileSync(join(src, 'files/book-1.epub'), 'one')
  writeFileSync(join(src, 'files/book-2.epub'), 'two')
  writeFileSync(join(src, 'covers/book-1.jpg'), 'cover')
  const db = join(root, 'stacks.db')
  spawnSync('/usr/bin/sqlite3', [db, "CREATE TABLE books (id TEXT); INSERT INTO books VALUES ('book-1');"])
  const beats = join(root, 'beats.txt')
  const heartbeat = join(root, 'heartbeat.sh')
  writeFileSync(heartbeat, `#!/bin/sh\necho "$@" >> '${beats}'\n`, { mode: 0o755 })
  const dest = join(root, 'backup')
  const run = (day: string, extra: Record<string, string> = {}) =>
    spawnSync('/bin/zsh', [join(root, 'repo/ops/backup.sh')], {
      encoding: 'utf8',
      env: {
        PATH: process.env.PATH,
        HOME: root,
        STACKS_BACKUP_SRC: src,
        STACKS_BACKUP_DB: db,
        STACKS_BACKUP_DIR: dest,
        STACKS_BACKUP_KEEP: '2',
        STACKS_BACKUP_DAY: day,
        STACKS_HEARTBEAT: heartbeat,
        ...extra,
      },
    })
  const beatLines = () => (existsSync(beats) ? readFileSync(beats, 'utf8').trim().split('\n') : [])
  return { root, src, db, dest, run, beatLines }
}

describe('ops/backup.sh', () => {
  let t: ReturnType<typeof setup>
  beforeEach(() => {
    t = setup()
  })
  afterEach(() => rmSync(t.root, { recursive: true, force: true }))

  it('copies the books, covers and database, keeps a dated database and reports success', () => {
    const r = t.run('2026-01-01')
    expect(r.status, r.stderr).toBe(0)
    expect(readdirSync(join(t.dest, 'files')).sort()).toEqual(['book-1.epub', 'book-2.epub'])
    expect(readdirSync(join(t.dest, 'covers'))).toEqual(['book-1.jpg'])
    for (const copy of ['stacks.db', 'history/stacks-2026-01-01.db']) {
      const q = spawnSync('/usr/bin/sqlite3', [join(t.dest, copy), 'SELECT id FROM books'], { encoding: 'utf8' })
      expect(q.stdout.trim()).toBe('book-1')
    }
    expect(t.beatLines()).toEqual(['stacks-backup 0 24'])
  })

  it('keeps a deleted book file in that night’s history instead of losing it', () => {
    t.run('2026-01-01')
    rmSync(join(t.src, 'files/book-2.epub'))
    expect(t.run('2026-01-02').status).toBe(0)
    expect(readdirSync(join(t.dest, 'files'))).toEqual(['book-1.epub'])
    expect(readFileSync(join(t.dest, 'history/removed-2026-01-02/files/book-2.epub'), 'utf8')).toBe('two')
  })

  it('keeps only the newest STACKS_BACKUP_KEEP nights of history', () => {
    for (const [i, day] of ['2026-01-01', '2026-01-02', '2026-01-03'].entries()) {
      writeFileSync(join(t.src, 'files/book-1.epub'), `edition ${"!".repeat(i + 1)}`)
      expect(t.run(day).status).toBe(0)
    }
    const history = readdirSync(join(t.dest, 'history')).sort()
    expect(history).toEqual(['removed-2026-01-02', 'removed-2026-01-03', 'stacks-2026-01-02.db', 'stacks-2026-01-03.db'])
  })

  it('keeps what a replaced book file held before', () => {
    t.run('2026-01-01')
    writeFileSync(join(t.src, 'files/book-1.epub'), 'one, revised')
    expect(t.run('2026-01-02').status).toBe(0)
    expect(readFileSync(join(t.dest, 'files/book-1.epub'), 'utf8')).toBe('one, revised')
    expect(readFileSync(join(t.dest, 'history/removed-2026-01-02/files/book-1.epub'), 'utf8')).toBe('one')
  })

  it('prunes history in a backup folder whose path has spaces', () => {
    rmSync(t.root, { recursive: true, force: true })
    t = setup('stacks backup with spaces-')
    for (const [i, day] of ['2026-01-01', '2026-01-02', '2026-01-03'].entries()) {
      writeFileSync(join(t.src, 'files/book-1.epub'), `edition ${'!'.repeat(i + 1)}`)
      const r = t.run(day)
      expect(r.status, r.stderr).toBe(0)
    }
    expect(readdirSync(join(t.dest, 'history')).sort()).toEqual([
      'removed-2026-01-02',
      'removed-2026-01-03',
      'stacks-2026-01-02.db',
      'stacks-2026-01-03.db',
    ])
    expect(existsSync(t.dest)).toBe(true)
  })

  it('refuses a retention that is not a whole number above 0', () => {
    const r = t.run('2026-01-01', { STACKS_BACKUP_KEEP: '0' })
    expect(r.status).not.toBe(0)
    expect(existsSync(join(t.dest, 'history'))).toBe(false)
  })

  it('fails and keeps the last good copy when the copied database is damaged', () => {
    t.run('2026-01-01')
    writeFileSync(t.db, 'not a database')
    const r = t.run('2026-01-02')
    expect(r.status).not.toBe(0)
    expect(t.beatLines().at(-1)).toMatch(/^stacks-backup [1-9]\d* 24 failed while /)
    const q = spawnSync('/usr/bin/sqlite3', [join(t.dest, 'stacks.db'), 'SELECT id FROM books'], { encoding: 'utf8' })
    expect(q.stdout.trim()).toBe('book-1')
  })

  it('fails loudly and reports it when the database is missing, leaving the last good copy', () => {
    t.run('2026-01-01')
    rmSync(t.db)
    const r = t.run('2026-01-02')
    expect(r.status).not.toBe(0)
    expect(r.stderr).toContain('backup FAILED')
    expect(t.beatLines().at(-1)).toMatch(/^stacks-backup [1-9]\d* 24 failed while finding the database/)
    expect(existsSync(join(t.dest, 'stacks.db'))).toBe(true)
  })

  it('fails and reports it when a copy step fails', () => {
    rmSync(join(t.src, 'covers'), { recursive: true })
    const r = t.run('2026-01-01')
    expect(r.status).not.toBe(0)
    expect(t.beatLines().at(-1)).toMatch(/^stacks-backup [1-9]\d* 24 failed while copying covers/)
  })
})
