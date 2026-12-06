import { mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { hashKey, identify } from '../../src/server/deviceKeys.ts'
import { addDevice, keyPath, readEntries, revokeDevice } from './keys.ts'

let dir: string
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'stacks-devkeys-'))
})
afterEach(() => rmSync(dir, { recursive: true, force: true }))

test('add writes a private key file and only its hash to the server list', () => {
  const path = addDevice(dir, 'iPhone')
  const key = readFileSync(path, 'utf8')
  expect(statSync(path).mode & 0o777).toBe(0o600)
  const hashes = readFileSync(join(dir, 'device-keys.json'), 'utf8')
  expect(hashes).not.toContain(key)
  expect(hashes).toContain(hashKey(key))
  expect(identify(readEntries(dir), key)).toEqual({ kind: 'device', name: 'iPhone' })
})

test('adding a device again replaces its key; the old one stops working', () => {
  const old = readFileSync(addDevice(dir, 'Mac'), 'utf8')
  const fresh = readFileSync(addDevice(dir, 'Mac'), 'utf8')
  expect(readEntries(dir)).toHaveLength(1)
  expect(identify(readEntries(dir), old).kind).toBe('unknown')
  expect(identify(readEntries(dir), fresh).kind).toBe('device')
})

test('revoke keeps the others working', () => {
  const pad = readFileSync(addDevice(dir, 'iPad'), 'utf8')
  const phone = readFileSync(addDevice(dir, 'iPhone'), 'utf8')
  revokeDevice(dir, 'iPad')
  expect(identify(readEntries(dir), pad).kind).toBe('revoked')
  expect(identify(readEntries(dir), phone).kind).toBe('device')
})

test('a device name cannot escape the folder', () => {
  expect(() => keyPath(dir, '../x')).toThrow()
})
