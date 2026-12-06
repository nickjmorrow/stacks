import { mkdtempSync, rmSync, utimesSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { Hono } from 'hono'
import { bearer, DeviceKeyFile, type DeviceKeyEntry, hashKey, identify, KeyChecker, newDeviceKey, parseKeysFile } from './deviceKeys.ts'

const PHONE = 'test-key-phone-0000000000000000000000000000'
const PAD = 'test-key-pad-00000000000000000000000000000000'
const ENTRIES: DeviceKeyEntry[] = [
  { name: 'iPhone', sha256: hashKey(PHONE) },
  { name: 'iPad', sha256: hashKey(PAD), revoked: true },
]

/** A tiny app with the same gate createApp puts in front of /api. */
function gated(enforce: boolean, log: string[] = []) {
  const keys = new KeyChecker({ entries: () => ENTRIES, enforce, log: (l) => log.push(l) })
  const app = new Hono()
  app.get('/api/health', (c) => c.json({ ok: true }))
  app.use('/api/*', async (c, next) => {
    if (!keys.check(c.req.header('authorization'))) return c.json({ error: 'a device key is required' }, 401)
    await next()
  })
  app.get('/api/library', (c) => c.json({ books: [] }))
  return app
}
const auth = (key: string) => ({ headers: { authorization: `Bearer ${key}` } })

describe('identify', () => {
  test('a valid key names its device', () => {
    expect(identify(ENTRIES, PHONE)).toEqual({ kind: 'device', name: 'iPhone' })
  })
  test('a wrong key is unknown', () => {
    expect(identify(ENTRIES, 'not-a-key')).toEqual({ kind: 'unknown' })
  })
  test('no key is missing', () => {
    expect(identify(ENTRIES, null)).toEqual({ kind: 'missing' })
  })
  test('a revoked key is refused by name', () => {
    expect(identify(ENTRIES, PAD)).toEqual({ kind: 'revoked', name: 'iPad' })
  })
})

test('bearer reads the key from the header only in the Bearer form', () => {
  expect(bearer('Bearer abc')).toBe('abc')
  expect(bearer('bearer abc ')).toBe('abc')
  expect(bearer('Basic abc')).toBeNull()
  expect(bearer(undefined)).toBeNull()
})

test('new keys are long, random and url-safe', () => {
  const a = newDeviceKey()
  expect(a).toMatch(/^[A-Za-z0-9_-]{43}$/)
  expect(newDeviceKey()).not.toBe(a)
})

describe('enforcement off', () => {
  test('every request goes through, and the log names the device or the missing key', async () => {
    const log: string[] = []
    const app = gated(false, log)
    expect((await app.request('/api/library', auth(PHONE))).status).toBe(200)
    expect((await app.request('/api/library')).status).toBe(200)
    expect((await app.request('/api/library', auth('wrong'))).status).toBe(200)
    expect((await app.request('/api/library', auth(PAD))).status).toBe(200)
    expect(log).toEqual(['key ok from iPhone', 'request without a key', 'unknown key', 'revoked key from iPad'])
  })
})

describe('enforcement on', () => {
  test('a valid key goes through', async () => {
    expect((await gated(true).request('/api/library', auth(PHONE))).status).toBe(200)
  })
  test('a missing, wrong or revoked key gets 401', async () => {
    const app = gated(true)
    expect((await app.request('/api/library')).status).toBe(401)
    expect((await app.request('/api/library', auth('wrong'))).status).toBe(401)
    expect((await app.request('/api/library', auth(PAD))).status).toBe(401)
  })
  test('no keys on file at all lets requests through and says so, rather than lock everyone out', () => {
    const log: string[] = []
    const keys = new KeyChecker({ entries: () => [], enforce: true, log: (l) => log.push(l) })
    expect(keys.check(undefined)).toBe(true)
    expect(log).toEqual(['device keys required, but none are on file: letting requests through'])
  })
  test('the health check stays open', async () => {
    expect((await gated(true).request('/api/health')).status).toBe(200)
  })
  test('the log never holds a key', async () => {
    const log: string[] = []
    const app = gated(true, log)
    await app.request('/api/library', auth(PHONE))
    await app.request('/api/library', auth('wrong-secret'))
    expect(log.join('\n')).not.toContain(PHONE)
    expect(log.join('\n')).not.toContain('wrong-secret')
    expect(log).toContain('unknown key (refused)')
  })
})

test('a device is logged at most once an hour', () => {
  let now = 0
  const log: string[] = []
  const keys = new KeyChecker({ entries: () => ENTRIES, enforce: false, log: (l) => log.push(l), now: () => now })
  keys.check(`Bearer ${PHONE}`)
  keys.check(`Bearer ${PHONE}`)
  now = 61 * 60 * 1000
  keys.check(`Bearer ${PHONE}`)
  expect(log).toEqual(['key ok from iPhone', 'key ok from iPhone'])
})

describe('DeviceKeyFile', () => {
  let dir: string
  beforeEach(() => {
    dir = mkdtempSync(join(tmpdir(), 'stacks-keys-'))
  })
  afterEach(() => rmSync(dir, { recursive: true, force: true }))

  test('no file means no keys', () => {
    expect(new DeviceKeyFile(join(dir, 'none.json')).current()).toEqual([])
  })

  test('reads the file again when it changes (revoking needs no restart)', () => {
    const path = join(dir, 'keys.json')
    writeFileSync(path, JSON.stringify({ devices: [{ name: 'iPhone', sha256: hashKey(PHONE) }] }))
    utimesSync(path, 1, 1)
    const file = new DeviceKeyFile(path)
    expect(identify(file.current(), PHONE).kind).toBe('device')
    writeFileSync(path, JSON.stringify({ devices: [{ name: 'iPhone', sha256: hashKey(PHONE), revoked: true }] }))
    utimesSync(path, 2, 2)
    expect(identify(file.current(), PHONE).kind).toBe('revoked')
  })

  test('a broken edit keeps the last good keys', () => {
    const path = join(dir, 'keys.json')
    writeFileSync(path, JSON.stringify({ devices: [{ name: 'iPhone', sha256: hashKey(PHONE) }] }))
    utimesSync(path, 1, 1)
    const file = new DeviceKeyFile(path)
    expect(file.current()).toHaveLength(1)
    writeFileSync(path, '{ not json')
    utimesSync(path, 2, 2)
    const err = vi.spyOn(console, 'error').mockImplementation(() => {})
    expect(file.current()).toHaveLength(1)
    err.mockRestore()
  })
})

test('parseKeysFile refuses entries without a name or a hex hash', () => {
  expect(() => parseKeysFile('{"devices":[{"name":"","sha256":"x"}]}')).toThrow(/name/)
  expect(() => parseKeysFile('{"devices":[{"name":"Mac","sha256":"nothex"}]}')).toThrow(/sha256/)
  expect(() => parseKeysFile('{}')).toThrow(/devices/)
})
