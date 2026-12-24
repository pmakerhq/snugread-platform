import { BLOCKS } from "./passage_text"

// Tells the links of a book that call a note from the others, and finds the note they call. EPUB 3 says which is
// which; most books only look like it, so a link counts when what it leads to looks like a note too.
// FootnoteHandler of foliate-js is not used: it takes any raised link for a note, reads one block of the note and
// leaves the reader without an answer when it fails.

const OPS = "http://www.idpf.org/2007/ops"
const REFERENCE = [ "noteref", "biblioref", "glossref", "doc-noteref", "doc-biblioref", "doc-glossref" ]
const BACK = [ "backlink", "doc-backlink" ]
const NOTE = [ "footnote", "endnote", "rearnote", "note", "doc-footnote", "doc-endnote" ]

// "1", "[12]", "iv.", "*", "††", "a)"
const LABEL = /^[[(]?(\d{1,4}|[ivxlc]{1,6}|[a-z]|[*†‡§¶#]{1,4})[\])]?[.:]?$/i
const STARTS_WITH_LABEL = /^[[(]?(\d{1,4}|[ivxlc]{1,6}|[a-z]|[*†‡§¶#]{1,4})(?![\p{L}\p{N}])/iu

const is = (element, names) =>
  [ element.getAttributeNS?.(OPS, "type"), element.getAttribute("epub:type"), element.getAttribute("role") ]
    .some(value => value?.split(/\s+/).some(name => names.includes(name)))
const labelOf = text => text.trim().match(STARTS_WITH_LABEL)?.[1].toLowerCase()
const blockOf = element => element.matches(BLOCKS) ? element : element.closest(BLOCKS)

const textBefore = (block, element) => {
  const range = block.ownerDocument.createRange()
  range.setStart(block, 0)
  range.setEndBefore(element)
  return range.toString().trim()
}

// "yes" for a link the book calls a note reference, "maybe" for one that has the looks of it, else null. A number at
// the start of its paragraph is the note itself, with its way back.
export const referenceKind = link => {
  if (is(link, REFERENCE)) return "yes"
  if (is(link, BACK) || !LABEL.test(link.textContent.trim())) return null
  const block = blockOf(link)
  return block && textBefore(block, link) ? "maybe" : null
}

// The Range of the note at `target` (what foliate-js found for the link: an element, a range, or 0 for none).
export const noteAt = target => {
  const element = target?.startContainer ? target.startContainer.parentElement : target
  if (!element?.ownerDocument) return null
  const typed = element.closest(NOTE.map(name => `[role~="${name}"]`).join()) ?? ancestors(element).find(parent => is(parent, NOTE))
  const block = typed ?? element.closest("li, aside, dd") ?? noteBlock(element)
  if (!block || block === element.ownerDocument.body) return null

  const range = element.ownerDocument.createRange()
  if (block.matches("li, aside, dd") || typed) range.selectNodeContents(block)
  else {
    range.selectNode(block)
    range.setEndAfter(lastBlock(block))
  }
  return range.toString().trim() || range.cloneContents().querySelector("img, svg") ? range : null
}

// Whether the note found for a "maybe" is one: it starts with the same mark, or leads back to the link.
export const answers = (range, link) => {
  if (labelOf(range.toString()) === labelOf(link.textContent)) return true
  const ids = ancestors(link).slice(0, 3).concat([ ...link.querySelectorAll("[id]") ]).map(({ id }) => id).filter(Boolean)
  const note = range.commonAncestorContainer
  const back = [ ...range.cloneContents().querySelectorAll("a[href]") ].some(a => ids.includes(a.getAttribute("href").split("#")[1]))
  return back || Boolean(note.matches?.("li, aside, dd") && (link.closest("sup") || link.querySelector("sup")))
}

const ancestors = element => {
  const found = []
  for (let parent = element; parent; parent = parent.parentElement) found.push(parent)
  return found
}

// An empty mark, <a id="note1"/>, stands before the paragraph it names.
const noteBlock = element => {
  const block = blockOf(element)
  if (block && block !== element.ownerDocument.body && block.textContent.trim() && !block.querySelector(BLOCKS)) return block
  const next = element.nextElementSibling
  return !element.textContent.trim() && next?.matches(BLOCKS) ? next : null
}

// A note of several paragraphs goes on until the next note. Without a next note nobody knows where it ends: its
// first paragraph is shown, "Go to note" has the rest.
const lastBlock = block => {
  let last = block
  for (let next = block.nextElementSibling; next; next = next.nextElementSibling) {
    if (next.matches("h1, h2, h3, h4, h5, h6, hr, section")) return block
    if (labelOf(next.textContent)?.match(/\d|[*†‡§¶#]/)) return last
    last = next
  }
  return block
}
