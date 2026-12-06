// Per-device keys. Each app sends `Authorization: Bearer <key>`; the server keeps only each key's SHA-256, one per
// device so one can be revoked. The file is read again whenever it changes, so adding or revoking a key needs no
// restart. While `enforce` is off a request without a valid key still goes through (and is logged), so devices can
// be seen using their keys before anything is refused.

import { createHash, randomBytes, timingSafeEqual } from 'node:crypto'
import { readFileSync, statSync } from 'node:fs'

export interface DeviceKeyEntry {
  /** A plain device name ("iPhone"): what the log says. */
  name: string
  /** Hex SHA-256 of the key. */
  sha256: string
  revoked?: boolean
}

export interface DeviceKeysFile {
  devices: DeviceKeyEntry[]
}

export type KeyResult = { kind: 'device'; name: string } | { kind: 'missing' } | { kind: 'unknown' } | { kind: 'revoked'; name: string }

/** A new key: 32 random bytes, base64url. */
export function newDeviceKey(): string {
  return randomBytes(32).toString('base64url')
}

export function hashKey(key: string): string {
  return createHash('sha256').update(key, 'utf8').digest('hex')
}

/** The key in an `Authorization: Bearer …` header, or null. */
export function bearer(header: string | undefined | null): string | null {
  const m = /^Bearer\s+(\S+)\s*$/i.exec(header ?? '')
  return m ? m[1]! : null
}

/** Which device a key belongs to. Compares every entry in constant time. */
export function identify(entries: readonly DeviceKeyEntry[], key: string | null): KeyResult {
  if (!key) return { kind: 'missing' }
  const got = Buffer.from(hashKey(key), 'hex')
  let found: DeviceKeyEntry | undefined
  for (const e of entries) {
    const want = Buffer.from(e.sha256, 'hex')
    if (want.length === got.length && timingSafeEqual(want, got)) found = e
  }
  if (!found) return { kind: 'unknown' }
  return found.revoked ? { kind: 'revoked', name: found.name } : { kind: 'device', name: found.name }
}

export function parseKeysFile(text: string): DeviceKeyEntry[] {
  const data = JSON.parse(text) as Partial<DeviceKeysFile>
  if (!Array.isArray(data.devices)) throw new Error('device keys file: "devices" must be a list')
  return data.devices.map((d, i) => {
    if (typeof d?.name !== 'string' || !d.name.trim()) throw new Error(`device keys file: device ${i} needs a name`)
    if (typeof d.sha256 !== 'string' || !/^[0-9a-f]{64}$/.test(d.sha256)) throw new Error(`device keys file: ${d.name} needs a hex sha256`)
    return { name: d.name, sha256: d.sha256, revoked: d.revoked === true }
  })
}

/** The keys from a file, read again when its modification time changes. A missing file means no keys. */
export class DeviceKeyFile {
  private entries: DeviceKeyEntry[] = []
  private mtime = -1
  private readonly path: string

  constructor(path: string) {
    this.path = path
  }

  current(): DeviceKeyEntry[] {
    let m: number
    try {
      m = statSync(this.path).mtimeMs
    } catch {
      this.entries = []
      this.mtime = -1
      return this.entries
    }
    if (m !== this.mtime) {
      try {
        this.entries = parseKeysFile(readFileSync(this.path, 'utf8'))
      } catch (err) {
        // Keep the last good list rather than lock everyone out over a bad edit.
        console.error('stacks: device keys:', err instanceof Error ? err.message : err)
      }
      this.mtime = m
    }
    return this.entries
  }
}

export interface KeyGate {
  /** The current keys. */
  entries: () => readonly DeviceKeyEntry[]
  /** Refuse requests without a valid key (401). Off: let them through and only log. */
  enforce: boolean
  /** Where a line goes; once an hour per device and outcome, never the key. */
  log?: (line: string) => void
  now?: () => number
}

const HOUR = 60 * 60 * 1000

/** Decides each request and logs, at most hourly, which device sent a valid key and which requests had none. */
export class KeyChecker {
  private readonly lastLogged = new Map<string, number>()
  private readonly gate: KeyGate

  constructor(gate: KeyGate) {
    this.gate = gate
  }

  get enforce(): boolean {
    return this.gate.enforce
  }

  /** True when the request may go on. */
  check(authorization: string | undefined | null): boolean {
    const entries = this.gate.entries()
    const result = identify(entries, bearer(authorization))
    const ok = result.kind === 'device'
    // The lock is on but there are no keys at all (the file is missing, or was broken from the start): refusing
    // everything would lock the owner out, so let requests through and say so loudly.
    if (this.gate.enforce && !ok && entries.length === 0) {
      this.note('device keys required, but none are on file: letting requests through')
      return true
    }
    const line =
      result.kind === 'device'
        ? `key ok from ${result.name}`
        : result.kind === 'revoked'
          ? `revoked key from ${result.name}`
          : result.kind === 'unknown'
            ? 'unknown key'
            : 'request without a key'
    this.note(ok || !this.gate.enforce ? line : `${line} (refused)`)
    return ok || !this.gate.enforce
  }

  private note(line: string): void {
    const now = (this.gate.now ?? Date.now)()
    const last = this.lastLogged.get(line)
    if (last !== undefined && now - last < HOUR) return
    this.lastLogged.set(line, now)
    ;(this.gate.log ?? ((l: string) => console.log(`stacks: ${l}`)))(line)
  }
}
