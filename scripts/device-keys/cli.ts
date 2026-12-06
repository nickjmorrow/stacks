// pnpm device-keys add <name> | revoke <name> | list
// Keys live in .keys/ (gitignored); ops/deploy.sh sends only the hashes to the server, and ops/provision-key.sh
// puts a device's key where its app picks it up. Nothing here prints a key.

import { join } from 'node:path'
import { addDevice, readEntries, revokeDevice } from './keys.ts'

const dir = join(import.meta.dirname, '../../.keys')
const [cmd, ...rest] = process.argv.slice(2)
const name = rest.join(' ').trim()

if (cmd === 'add' && name) {
  const had = readEntries(dir).some((e) => e.name === name)
  addDevice(dir, name)
  if (had) console.log(`device-keys: ${name} had a key; its old one stops working once you deploy, so provision ${name} again`)
  console.log(`device-keys: made a key for ${name} (in .keys/; deploy to send its hash, then provision the device)`)
} else if (cmd === 'revoke' && name) {
  revokeDevice(dir, name)
  console.log(`device-keys: revoked ${name}; deploy to make the server refuse it`)
} else if (cmd === 'list') {
  for (const e of readEntries(dir)) console.log(`${e.name}${e.revoked ? ' (revoked)' : ''}`)
} else {
  console.error('usage: pnpm device-keys add <name> | revoke <name> | list')
  process.exit(1)
}
