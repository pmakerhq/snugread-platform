import { TTS } from "foliate-js/tts.js"
import { textWalker } from "foliate-js/text-walker.js"

// Pleasant to look at, not to hear: note marks and the notes themselves, page numbers of the printed book, blocks
// of code, formulas, the pronunciation written over a word. [*|type] is epub:type, whatever its prefix.
const SILENT = [
  "script, style, pre, math, svg, rt, rp, [hidden], [aria-hidden=true], .pagenum",
  ...[ "noteref", "pagebreak", "footnote", "endnote", "endnotes" ].map(role => `[role~=doc-${role}]`),
  ...[ "noteref", "pagebreak", "footnote", "footnotes", "endnote", "endnotes", "rearnote", "rearnotes", "toc" ].map(type => `[*|type~=${type}]`)
].join(", ")
// "12", "[3]" or "*" in a link: a note mark in the many books that do not say so.
const NOTE_MARK = /^[\s[(]*(\d{1,3}|[*†‡§]+)[\s\])]*$/
// Intl.Segmenter ends a sentence after these.
const ABBREVIATION = /(?:^|[^\p{L}])(?:\p{Lu}|Mr|Mrs|Ms|Dr|St|Prof|Rev|Capt|Col|Gen|Lt|Sgt|Hon|MM|Mme|Mlle|Mgr|Sra|Sig)\.\s*$/u

// It also ends one at each line break, and many files wrap their lines. As long as before: the engine counts letters.
const unwrap = text => text.replace(/[\n\r\u0085\u2028\u2029]/g, " ")

const silent = element => element.matches(SILENT) ||
  (element.matches("a[href], sup") && NOTE_MARK.test(element.textContent) && (element.closest("a[href]") || element.querySelector("a[href]")))

const accept = node => {
  if (node.nodeType === Node.ELEMENT_NODE) return NodeFilter.FILTER_SKIP
  for (let element = node.parentElement; element; element = element.parentElement) if (silent(element)) return NodeFilter.FILTER_REJECT
  return NodeFilter.FILTER_ACCEPT
}

// What a voice says for a range of the book.
export const spokenText = range => {
  const fragment = range.cloneContents()
  fragment.querySelectorAll("*").forEach(element => silent(element) && element.remove())
  fragment.querySelectorAll("br, td, th").forEach(element => element.after(" "))
  return fragment.textContent.replaceAll("\u00AD", "").replace(/\s+/g, " ").trim()
}

// The engine's ranges run over the blank text between two blocks: only the words are marked, and their language counts.
const trim = range => {
  const nodes = range.startContainer.ownerDocument.createNodeIterator(range.commonAncestorContainer, NodeFilter.SHOW_TEXT)
  const { startContainer, startOffset, endContainer, endOffset } = range
  let start, end
  for (let node = nodes.nextNode(); node; node = nodes.nextNode()) {
    if (!range.intersectsNode(node)) continue
    const from = node === startContainer ? startOffset : 0
    const text = node.data.slice(from, node === endContainer ? endOffset : undefined)
    if (!text.trim()) continue
    start ??= [ node, from + text.search(/\S/) ]
    end = [ node, from + text.trimEnd().length ]
  }
  range.setStart(...start)
  range.setEnd(...end)
  return range
}

const LANGUAGE = /^(?!und|mul|zxx)[a-z]{2,3}([-_]|$)/i
export const canonicalLanguage = lang => {
  try { return LANGUAGE.test(lang) ? Intl.getCanonicalLocales(lang.replaceAll("_", "-"))[0] : null } catch { return null }
}
// The engine cuts the text with Intl.Segmenter, which throws on a missing or malformed language ("en_US", "French").
// Only the page on screen is corrected, never the file.
const fixLanguages = (doc, fallback) => {
  for (const element of [ doc.documentElement, ...doc.querySelectorAll("*") ]) {
    const lang = element.getAttribute("lang") || element.getAttribute("xml:lang")
    if (lang === null && element !== doc.documentElement) continue
    const known = canonicalLanguage(lang)
    element.removeAttribute("xml:lang")
    if (known) element.lang = known
    else if (element === doc.documentElement) element.lang = fallback
    else element.removeAttribute("lang")
  }
}

// The sentences of a section on screen, one at a time in both directions: { range, text, lang }. Built on the
// engine's TTS, which gives one block at a time and its sentences as marks numbered from 0.
export class Sentences {
  constructor(doc, fallbackLanguage) {
    fixLanguages(doc, fallbackLanguage)
    this.doc = doc
    this.tts = new TTS(doc, (root, cut) => textWalker(root, (texts, ...rest) => cut(texts.map(unwrap), ...rest), accept), range => { this.found = range }, "sentence")
    this.block = []
    this.at = -1
  }

  get current() { return this.block[this.at] ?? null }

  // The first one that starts in the range or after it.
  from(range) {
    if (!this.doc.body?.textContent.trim()) return null
    this.tts.from(range)
    this.block = this.read()
    this.at = this.block.findIndex(sentence => range.compareBoundaryPoints(Range.START_TO_START, sentence.range) <= 0)
    if (this.at >= 0) return this.current

    this.at = this.block.length
    return this.next()
  }

  next() {
    if (this.at + 1 < this.block.length) return this.block[++this.at]
    while (this.tts.next()) {
      this.block = this.read()
      this.at = 0
      if (this.current) return this.current
    }
    this.at = this.block.length
    return null
  }

  // Stays on the first one of the section.
  previous() {
    if (this.at > 0) return this.block[--this.at]
    while (this.tts.prev()) {
      this.block = this.read()
      this.at = this.block.length - 1
      if (this.current) return this.current
    }
    return this.from(this.start())
  }

  start() {
    const range = this.doc.createRange()
    range.setStart(this.doc.body, 0)
    return range
  }

  // The sentences of the block the engine is on.
  read() {
    const sentences = []
    for (let mark = 0; ; mark++) {
      this.found = null
      this.tts.setMark(String(mark))
      if (!this.found) break

      const range = this.found
      const text = spokenText(range)
      const last = sentences.at(-1)
      // "Mr." is not the end of a sentence, nor is the "Ah!" of: "Ah!" said he.
      if (last && (ABBREVIATION.test(last.text) || /^\p{Ll}/u.test(text))) {
        last.range.setEnd(range.endContainer, range.endOffset)
        last.text = spokenText(last.range)
      } else sentences.push({ range, text })
    }
    return sentences.filter(({ text }) => /[\p{L}\p{N}]/u.test(text))
      .map(({ range, text }) => ({ range: trim(range), text, lang: range.startContainer.parentElement.closest("[lang]")?.lang }))
  }
}
