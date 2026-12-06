import { readEpubMetadata } from '../../src/epub/metadata.ts'
import { sampleEpub } from './main.ts'

test('a sample EPUB reads back its title, author and cover', () => {
  const md = readEpubMetadata(sampleEpub({ title: 'A Made-Up Book', author: 'An Author', color: [10, 20, 30] }))
  expect(md.title).toBe('A Made-Up Book')
  expect(md.authors).toEqual(['An Author'])
  expect(md.cover?.mediaType).toBe('image/png')
})
