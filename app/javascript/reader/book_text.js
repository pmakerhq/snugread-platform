import { search } from "foliate-js/search.js"
import { BLOCKS } from "./passage_text"

// The text of an open book for the search panel, one section (EPUB, MOBI) or page (PDF) at a time. A place in it is
// a count of characters from the start of the section, the same in the file and in the document on screen, so results
// hold no DOM.
//
// The matching is the one of foliate-js: case, accents, kinds of apostrophe, soft hyphens and line wrapping do not
// matter. Its view.search() is not used: it draws every match, cuts the words around them and knows no limit. Nor is
// PDFFindController, which jumps to the first match and can be neither stopped nor followed.

const NOT_TEXT = "script, style, template, rt, rp"
const MARK = "reader-search"
const CHUNK = 50_000
const BEFORE = 40
const AFTER = 80

// Same words written another way. Letters of a PDF font are often drawn joined.
const SPELLINGS = [ [ "œ", "oe" ], [ "æ", "ae" ], [ "ß", "ss" ] ]
const JOINED = [ [ "ﬃ", "ffi" ], [ "ﬄ", "ffl" ], [ "ﬀ", "ff" ], [ "ﬁ", "fi" ], [ "ﬂ", "fl" ] ]

const textNodes = root => {
  const walker = root.ownerDocument.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, node =>
    node.nodeType === Node.TEXT_NODE || node.localName === "br" ? NodeFilter.FILTER_ACCEPT
      : node.matches(NOT_TEXT) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_SKIP)
  const nodes = []
  for (let node = walker.nextNode(); node; node = walker.nextNode()) nodes.push(node)
  return nodes
}

// [{ text, start }]: a line break, which has no place of its own, stands between two blocks.
const piecesOf = root => {
  const pieces = []
  let start = 0
  let block
  for (const node of textNodes(root)) {
    const parent = node.length === undefined ? null : node.parentElement.closest(BLOCKS)
    if (parent !== block && pieces.length) pieces.push({ text: "\n", start })
    block = parent
    if (!node.length) continue
    pieces.push({ text: node.data, start })
    start += node.length
  }
  return pieces
}

const rangeAt = (root, start, end) => {
  const range = root.ownerDocument.createRange()
  let position = 0
  for (const node of textNodes(root)) {
    if (!node.length) continue
    const next = position + node.length
    if (start >= position && start < next) range.setStart(node, start - position)
    if (end <= next) {
      range.setEnd(node, end - position)
      return range
    }
    position = next
  }
  return range
}

const placeOfEnd = (root, range) => {
  let position = 0
  for (const node of textNodes(root)) {
    if (!node.length) continue
    if (node === range.endContainer) return position + range.endOffset
    if (range.comparePoint(node, 0) > 0) return position
    position += node.length
  }
  return position
}

const spellings = (query, pairs) => {
  const written = (text, from, to) => pairs.reduce((result, pair) => result.replaceAll(pair[from], pair[to]), text)
  return new Set([ query, written(query, 0, 1), written(query, 1, 0) ])
}

// Every match of the query, in order: { start, end, before, match, after }.
const matchesIn = (pieces, query, locales, joined) => {
  const queries = new Set([ ...spellings(query.toLowerCase(), SPELLINGS) ].flatMap(text => joined ? [ ...spellings(text, JOINED) ] : [ text ]))
  const found = []
  const words = (from, to) => pieces.slice(from, to).map(({ text }) => text).join("")

  for (let first = 0, last; first < pieces.length; first = last) {
    // Cut between two blocks, so that a match is whole.
    let size = 0
    for (last = first; last < pieces.length && (size < CHUNK || pieces[last - 1].text !== "\n"); last++) size += pieces[last].text.length
    const chunk = pieces.slice(first, last).map(({ text }) => text)
    for (const text of queries) {
      for (const { range } of search(chunk, text, { locales, granularity: "grapheme" })) {
        const [ from, to ] = [ first + range.startIndex, first + range.endIndex ]
        found.push({
          start: pieces[from].start + range.startOffset,
          end: pieces[to].start + range.endOffset,
          before: excerptBefore(words(Math.max(0, from - 20), from) + pieces[from].text.slice(0, range.startOffset)),
          match: tidy(from === to ? pieces[from].text.slice(range.startOffset, range.endOffset)
            : pieces[from].text.slice(range.startOffset) + words(from + 1, to) + pieces[to].text.slice(0, range.endOffset)),
          after: excerptAfter(pieces[to].text.slice(range.endOffset) + words(to + 1, to + 20))
        })
      }
    }
  }
  return queries.size > 1 ? found.sort((a, b) => a.start - b.start) : found
}

const tidy = text => text.replace(/\u00AD/g, "").replace(/\s+/g, " ")
const excerptBefore = text => {
  const line = tidy(text.slice(-BEFORE * 3)).trimStart()
  return line.length > BEFORE ? `…${line.slice(-BEFORE).replace(/^\S*\s/, "")}` : line
}
const excerptAfter = text => {
  const line = tidy(text.slice(0, AFTER * 3)).trimEnd()
  return line.length > AFTER ? `${line.slice(0, AFTER).replace(/\s\S*$/, "")}…` : line
}

// Drawn by the browser over the text (CSS Custom Highlight API): the document of the book is left as it is.
let marked
export const mark = range => {
  unmark()
  const { CSS, Highlight } = range.startContainer.ownerDocument.defaultView
  if (!Highlight || !CSS.highlights) return
  marked = CSS.highlights
  marked.set(MARK, new Highlight(range))
}
export const unmark = () => marked?.delete(MARK)

// Runs over the pieces of a book until the signal aborts: yields { progress, results } for each.
async function* run(count, find, signal) {
  let paused = performance.now()
  for (let at = 0; at < count; at++) {
    const results = await find(at)
    if (performance.now() - paused > 12) {
      await new Promise(resolve => setTimeout(resolve))
      paused = performance.now()
    }
    if (signal.aborted) return
    yield { progress: (at + 1) / count, results }
  }
}

export class ReflowableText {
  constructor(view) {
    this.view = view
    this.reached = { index: 0, place: 0 }
  }

  // Remembers how far the reader went: the end of the page on screen.
  read({ locator, index, range }) {
    if (locator.locations.totalProgression >= 1) this.reached = { index: Infinity, place: Infinity }
    if (index < this.reached.index) return
    const place = range ? placeOfEnd(range.startContainer.ownerDocument.body, range) : Infinity
    if (index > this.reached.index || place > this.reached.place) this.reached = { index, place }
  }

  search(query, { whole, language, signal }) {
    const { sections } = this.view.book
    const count = whole ? sections.length : Math.min(sections.length, this.reached.index + 1)
    return run(count, index => this.find(index, query, { whole, language }), signal)
  }

  async find(index, query, { whole, language }) {
    const body = (await this.view.book.sections[index].createDocument?.())?.body
    if (!body) return []

    let matches = matchesIn(piecesOf(body), query, language)
    if (!whole && index === this.reached.index) matches = matches.filter(({ end }) => end <= this.reached.place)
    this.addChapters(matches, body, index)
    return matches.map(match => ({ ...match, target: { index, anchor: doc => this.show(doc, match) } }))
  }

  // Chapters come in the order of the text: when the first and last match share one, so do the others.
  addChapters(matches, body, index, first = 0, last = matches.length - 1) {
    if (last < first) return
    const chapterOf = match => match.chapter ??= this.view.getProgressOf(index, rangeAt(body, match.start, match.end)).tocItem ?? { id: "" }
    if (chapterOf(matches[first]).id === chapterOf(matches[last]).id) {
      for (let at = first + 1; at < last; at++) matches[at].chapter = matches[first].chapter
    } else if (last - first > 1) {
      const middle = (first + last) >> 1
      this.addChapters(matches, body, index, first, middle)
      this.addChapters(matches, body, index, middle, last)
    }
  }

  show(doc, { start, end }) {
    const range = rangeAt(doc.body, start, end)
    mark(range)
    return range
  }
}

export class PdfText {
  constructor(pdf) {
    this.pdf = pdf
    this.pages = new Map()
    this.reached = 1
  }

  read({ locator }) {
    this.reached = Math.max(this.reached, locator.locations.position)
  }

  search(query, { whole, language, signal }) {
    return run(whole ? this.pdf.numPages : this.reached, at => this.find(at + 1, query, language), signal)
  }

  async find(page, query, language) {
    const chapters = await (this.chapters ??= this.loadChapters())
    const chapter = chapters.findLast(entry => entry.page <= page) ?? { id: "" }
    return matchesIn(await this.piecesOf(page), query, language, true)
      .map(match => ({ ...match, chapter, page, target: { page, show: layer => this.show(layer, match) } }))
  }

  // The words as they are in the text layer the viewer puts over the page. A word cut at the end of a line is one word.
  async piecesOf(number) {
    if (this.pages.has(number)) return this.pages.get(number)

    const page = await this.pdf.getPage(number)
    const { items } = await page.getTextContent({ disableNormalization: true })
    const pieces = []
    let start = 0
    for (const { str, hasEOL } of items) {
      if (str === undefined) continue
      const cut = hasEOL && /\p{L}[-\u2010]$/u.test(str)
      pieces.push({ text: cut ? str.slice(0, -1) : str, start })
      start += str.length
      if (hasEOL && !cut) pieces.push({ text: "\n", start })
    }
    this.pages.set(number, pieces)
    return pieces
  }

  // The outline with the page of each entry, in the order of the pages.
  async loadChapters() {
    const entries = []
    const collect = async items => {
      for (const { title, dest, items: inside } of items) {
        try {
          const [ ref ] = typeof dest === "string" ? await this.pdf.getDestination(dest) : dest
          const index = Number.isInteger(ref) ? ref : await this.pdf.getPageIndex(ref)
          entries.push({ id: entries.length, label: title, page: index + 1 })
        } catch { /* An entry that leads nowhere names no page. */ }
        await collect(inside ?? [])
      }
    }
    await collect(await this.pdf.getOutline().catch(() => null) ?? [])
    return entries.sort((a, b) => a.page - b.page)
  }

  show(layer, { start, end }) {
    const range = rangeAt(layer, start, end)
    mark(range)
    range.startContainer.parentElement?.scrollIntoView({ block: "nearest", inline: "nearest" })
  }
}
