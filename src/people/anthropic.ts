// The Claude call behind "People in this book", and where its API key comes from.

import { readFileSync } from 'node:fs'
import Anthropic from '@anthropic-ai/sdk'
import { PeopleError, type PeoplePort, type PeopleRequest, type Person } from './people.ts'

const MAX_PEOPLE = 25

/** The key from the file when it exists, else ANTHROPIC_API_KEY; null when neither gives one. */
export function resolveApiKey(keyFile: string, env: Record<string, string | undefined>): string | null {
  let fromFile = ''
  try {
    fromFile = readFileSync(keyFile, 'utf8').trim()
  } catch {
    // absent or unreadable: fall back to the environment
  }
  return fromFile || env.ANTHROPIC_API_KEY?.trim() || null
}

export const PEOPLE_SCHEMA = {
  type: 'object',
  properties: {
    people: {
      type: 'array',
      items: {
        type: 'object',
        properties: { name: { type: 'string' }, role: { type: 'string' }, summary: { type: 'string' } },
        required: ['name', 'role', 'summary'],
        additionalProperties: false,
      },
    },
  },
  required: ['people'],
  additionalProperties: false,
} as const

const SYSTEM = `You help a reader keep track of the people in a book they are partway through. You are given only the part of the book they have read so far.
Rules:
- Use ONLY the text you are given. Never guess at later events or use outside knowledge of the book, even if you recognise it.
- Keep every summary spoiler-free and true as of the end of the text you were given.
- "role" is a few words, for example "the narrator's sister". "summary" is one or two sentences.
- Order the list by importance to the story so far, and list at most ${MAX_PEOPLE} people.
- For fiction, list the characters. For nonfiction, list the real people the text discusses.`

/** The user message for a request: the whole text so far, or the previous list plus the new passage. */
export function buildPrompt(req: PeopleRequest): string {
  if (req.previous) {
    return `Here is the current list of people, written from the earlier part of the book:\n\n${JSON.stringify({ people: req.previous })}\n\nUpdate this list with what the following new passage adds: new people, and anything new about the people already listed. Keep the list true as of the end of this passage.\n\n<new_passage>\n${req.text}\n</new_passage>`
  }
  return `Write the list of people from the text of the book read so far.\n\n<text_so_far>\n${req.text}\n</text_so_far>`
}

function parsePeople(raw: string): Person[] {
  const parsed = JSON.parse(raw) as { people?: unknown }
  if (!Array.isArray(parsed.people)) throw new Error('no people list')
  return parsed.people.slice(0, MAX_PEOPLE).map((p) => {
    const o = p as Record<string, unknown>
    return { name: String(o.name), role: String(o.role), summary: String(o.summary) }
  })
}

export interface AnthropicPeopleOptions {
  keyFile: string
  env: Record<string, string | undefined>
  model: string
}

/** The real Claude call. The client is built on first use, so a server without a key still starts and answers 503. */
export function anthropicPeople(opts: AnthropicPeopleOptions): PeoplePort {
  let client: Anthropic | null = null
  return async (req) => {
    if (!client) {
      const apiKey = resolveApiKey(opts.keyFile, opts.env)
      if (!apiKey) throw new PeopleError(503, 'People needs an Anthropic API key on the server')
      client = new Anthropic({ apiKey })
    }
    let message: Anthropic.Beta.BetaMessage
    try {
      // If the model declines, the API retries on a fallback model it picks for the kind of refusal.
      message = await client.beta.messages
        .stream({
          betas: ['server-side-fallback-2026-07-01'],
          fallbacks: 'default',
          model: opts.model,
          max_tokens: 16000,
          system: SYSTEM,
          messages: [{ role: 'user', content: buildPrompt(req) }],
          output_config: { effort: 'low', format: { type: 'json_schema', schema: PEOPLE_SCHEMA } },
        })
        .finalMessage()
    } catch (err) {
      throw new PeopleError(502, `the Anthropic API failed: ${err instanceof Error ? err.message : String(err)}`)
    }
    if (message.stop_reason === 'refusal') throw new PeopleError(502, 'Claude declined to write this list')
    if (message.stop_reason === 'max_tokens') throw new PeopleError(502, 'the list was cut off before it finished')
    const text = message.content.flatMap((b) => (b.type === 'text' ? [b.text] : [])).join('')
    try {
      return parsePeople(text)
    } catch {
      throw new PeopleError(502, 'Claude answered in an unexpected form')
    }
  }
}
