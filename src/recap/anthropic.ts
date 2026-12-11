// The Claude call behind "Just read". It uses the same key as People (see people/anthropic.ts).

import Anthropic from '@anthropic-ai/sdk'
import { resolveApiKey } from '../people/anthropic.ts'
import type { RecapPort, RecapRequest } from './recap.ts'

export const RECAP_SYSTEM = `You write a short "just read" recap for a reader picking a book back up. You are given the passage they read in their last sitting, ending exactly where they stopped.
Rules:
- Two or three sentences, at most 40 words, in the present tense: where things stand now, then what just happened.
- Use ONLY the passage. Never use outside knowledge of the book, even if you recognise it, and never hint at anything past the end of the passage.
- Never invent events, names or details that are not in the passage. If the passage is mostly front matter, notes or an index, say plainly what it covers.
- For nonfiction, recap the argument or topic just covered instead of events.
- Plain prose only: no title, no heading, no quotation of the passage, no markdown.`

/** The user message: the book's name and author, then the passage. */
export function buildRecapPrompt(req: RecapRequest): string {
  const by = req.author ? ` by ${req.author}` : ''
  return `The book is "${req.title}"${by}. Here is the passage just read:\n\n<passage>\n${req.passage}\n</passage>\n\nWrite the recap.`
}

export interface AnthropicRecapOptions {
  keyFile: string
  env: Record<string, string | undefined>
  model: string
}

/** The real Claude call. The client is built on first use, so a server without a key still starts (a recap then fails). */
export function anthropicRecap(opts: AnthropicRecapOptions): RecapPort {
  let client: Anthropic | null = null
  return async (req) => {
    if (!client) {
      const apiKey = resolveApiKey(opts.keyFile, opts.env)
      if (!apiKey) throw new Error('no Anthropic API key on the server')
      client = new Anthropic({ apiKey })
    }
    const message = await client.messages.create({
      model: opts.model,
      max_tokens: 2000,
      system: RECAP_SYSTEM,
      messages: [{ role: 'user', content: buildRecapPrompt(req) }],
      output_config: { effort: 'low' },
    })
    if (message.stop_reason === 'refusal') throw new Error('Claude declined to write this recap')
    if (message.stop_reason === 'max_tokens') throw new Error('the recap was cut off')
    return message.content
      .flatMap((b) => (b.type === 'text' ? [b.text] : []))
      .join('')
      .trim()
  }
}
