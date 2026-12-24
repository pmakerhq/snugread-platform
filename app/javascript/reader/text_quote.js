// Finds a highlight by its words: the quote of docs/decisions/0004-text-anchor.md, `text` in a Readium Locator.

// Characters kept on each side of the quote: what Readium keeps, enough to tell repeated sentences apart.
const CONTEXT = 200
// Characters that must match on each side, up to the end of the section, for a quote found outside its own section.
const PROOF = 30
const LONG = 1000
// Readers disagree on these when they copy a selection: spaces and line breaks (a new paragraph is one, or nothing),
// soft hyphens, zero-width spaces and word joiners. The comparison leaves them out.
const IGNORED = /[\s\u00AD\u200B\u2060]/g

const textOf = body => {
  const range = body.ownerDocument.createRange()
  range.selectNodeContents(body)
  return range.toString()
}

// One character as it is compared. A copied selection has the capitals set by the book's CSS (text-transform) and
// the italic letters of MathML, which are other characters: compatibility forms and case are folded.
const forms = new Map()
const formOf = char => {
  if (!forms.has(char)) forms.set(char, char.normalize("NFKD").toUpperCase().toLowerCase().replace(IGNORED, ""))
  return forms.get(char)
}

// The text to compare, and where each of its characters starts and ends in the original.
const comparable = text => {
  const [ parts, starts, ends ] = [ [], [], [] ]
  let at = 0
  for (const char of text) {
    const form = formOf(char)
    for (let unit = 0; unit < form.length; unit++) {
      starts.push(at)
      ends.push(at + char.length)
    }
    parts.push(form)
    at += char.length
  }
  return { text: parts.join(""), starts, ends, length: at }
}

// Sections do not change while a book is open, and hold many highlights.
const sections = new WeakMap()
const comparableSection = body => {
  if (!sections.has(body)) sections.set(body, comparable(textOf(body)))
  return sections.get(body)
}

const rangeBetween = (body, start, end) => {
  const range = body.ownerDocument.createRange()
  const walker = body.ownerDocument.createTreeWalker(body, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_CDATA_SECTION)
  let position = 0
  let started = false
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const next = position + node.length
    if (!started && start < next) {
      range.setStart(node, start - position)
      started = true
    }
    if (started && end <= next) {
      range.setEnd(node, end - position)
      return range
    }
    position = next
  }
  return null
}

// How many characters around text[start...end] match the expected context, on each side.
const sharedContext = (text, start, end, before, after) => {
  let left = 0
  let right = 0
  while (left < before.length && text[start - 1 - left] === before[before.length - 1 - left]) left++
  while (right < after.length && text[end + right] === after[right]) right++
  return { left, right }
}

// The quote of a range and where it starts in its section (0 to 1). The text is the document's own, as
// Range.toString() gives it, so that another reader finds it unchanged. The range comes back with its ends in text
// nodes: the engine's CFIs lose an end that is an element, which a browser may give.
export const quote = (body, range, maxLength) => {
  const full = textOf(body)
  const lead = body.ownerDocument.createRange()
  lead.selectNodeContents(body)
  lead.setEnd(range.startContainer, range.startOffset)
  const start = lead.toString().length
  const selected = range.toString()
  const highlight = selected.slice(0, maxLength).replace(/[\uD800-\uDBFF]$/, "") // not half of a surrogate pair
  const end = start + highlight.length
  return {
    range: rangeBetween(body, start, start + selected.length),
    progression: full.length ? start / full.length : 0,
    // The context can be cut inside a surrogate pair too, which is not valid JSON.
    text: {
      before: full.slice(Math.max(0, start - CONTEXT), start).toWellFormed(),
      highlight: highlight.toWellFormed(),
      after: full.slice(end, end + CONTEXT).toWellFormed()
    }
  }
}

// Whether a place of a comparable text is between two characters of the original, and not before the accent of one.
const isBoundary = ({ text, starts }, at) => at === 0 || at === text.length || (starts[at] !== starts[at - 1] && !/^\p{M}/u.test(text.slice(at, at + 2)))

// Whether the text is the quoted one; a long quote may have been cut and only has to start it.
export const sameText = (text, highlight) => {
  const [ actual, expected ] = [ comparable(text).text, comparable(highlight).text ]
  return highlight.length >= LONG ? actual.startsWith(expected) : actual === expected
}

// The range of a quote in a section, null when it is not there. Of several matches, the one with the most
// matching words around it wins, then the nearest to `progression`. With `contextOnly` the words around it must match,
// and there must be some: a title page can hold the quote and nothing else.
// ponytail: spaces are ignored, so "a nice" also matches "an ice"; the context tells them apart.
const locate = (body, { before, highlight, after }, { progression, contextOnly = false }) => {
  const section = comparableSection(body)
  const { text, starts, ends, length } = section
  // Native clients may send null for the parts they do not have.
  const [ prefix, expected, suffix ] = [ before, highlight, after ].map(part => comparable(part ?? "").text)
  if (!expected || (contextOnly && !prefix && !suffix)) return null

  let best = null
  for (let start = text.indexOf(expected); start >= 0; start = text.indexOf(expected, start + 1)) {
    const end = start + expected.length
    // A long quote may have been cut anywhere.
    if (!isBoundary(section, start) || (highlight.length < LONG && !isBoundary(section, end))) continue
    const { left, right } = sharedContext(text, start, end, prefix, suffix)
    if (contextOnly && (left < Math.min(PROOF, prefix.length, start) || right < Math.min(PROOF, suffix.length, text.length - end))) continue
    const context = left + right
    if (contextOnly && context < Math.min(PROOF, prefix.length + suffix.length)) continue
    const distance = Math.abs(starts[start] / length - (progression ?? 0))
    if (!best || context > best.context || (context === best.context && distance < best.distance)) best = { start, end, context, distance }
  }
  return best && rangeBetween(body, starts[best.start], ends[best.end - 1])
}

// Where a quote is in the book, { index, range }: in its own section (home, null when unknown), then in the others, where
// the words around it must match too. documentOf gives the document of a section, or null.
export const search = async (book, home, words, progression, documentOf) => {
  for (const index of new Set([ home, ...book.sections.keys() ])) {
    const doc = book.sections[index] && await documentOf(index)
    const range = doc?.body && locate(doc.body, words, { progression, contextOnly: index !== home })
    if (range) return { index, range }
  }
  return null
}
