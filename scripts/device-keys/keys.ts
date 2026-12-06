// The per-device key store on the machine that builds the apps: `.keys/` (gitignored), one raw key per device
// (`<name>.key`, mode 600) and `device-keys.json`, the hashes the server reads. Keys are never printed.

import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { type DeviceKeyEntry, hashKey, newDeviceKey, parseKeysFile } from '../../src/server/deviceKeys.ts'

export const HASHES = 'device-keys.json'

export function keyPath(dir: string, name: string): string {
  if (!/^[A-Za-z0-9_-]+$/.test(name)) throw new Error('a device name is letters, digits, _ or - (no spaces)')
  return join(dir, `${name}.key`)
}

export function readEntries(dir: string): DeviceKeyEntry[] {
  const path = join(dir, HASHES)
  return existsSync(path) ? parseKeysFile(readFileSync(path, 'utf8')) : []
}

function writeEntries(dir: string, devices: DeviceKeyEntry[]): void {
  const path = join(dir, HASHES)
  writeFileSync(path, `${JSON.stringify({ devices }, null, 2)}\n`, { mode: 0o600 })
  chmodSync(path, 0o600)
}

/** Makes a key for `name` (replacing any earlier one) and records its hash. Returns where the key is. */
export function addDevice(dir: string, name: string): string {
  mkdirSync(dir, { recursive: true, mode: 0o700 })
  const key = newDeviceKey()
  const path = keyPath(dir, name)
  writeFileSync(path, key, { mode: 0o600 })
  chmodSync(path, 0o600)
  writeEntries(dir, [...readEntries(dir).filter((e) => e.name !== name), { name, sha256: hashKey(key) }])
  return path
}

/** Marks a device's key revoked; the server refuses it once the hashes are deployed. */
export function revokeDevice(dir: string, name: string): void {
  const entries = readEntries(dir)
  if (!entries.some((e) => e.name === name)) throw new Error(`no device named ${name}`)
  writeEntries(
    dir,
    entries.map((e) => (e.name === name ? { ...e, revoked: true } : e)),
  )
}
