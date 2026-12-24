// Where a place is in a section, counted in letters: without spaces nor soft hyphens, which differ between the file, the
// page and the server (Extractors.letters). The server gives the places of an audiobook as shares of that count.
const SKIPPED = "script, style, title"
const NOT_LETTERS = /[\s\u0085\u00AD]/
const counted = new WeakMap()

export class Letters {
  static of(doc) {
    if (!counted.has(doc)) counted.set(doc, new Letters(doc))
    return counted.get(doc)
  }

  constructor(doc) {
    this.doc = doc
    this.nodes = []
    this.total = 0
    const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      if (node.parentElement.closest(SKIPPED)) continue
      const size = this.count(node.data)
      if (!size) continue
      this.nodes.push({ node, start: this.total, size })
      this.total += size
    }
  }

  count(text) {
    let size = 0
    for (const letter of text) if (!NOT_LETTERS.test(letter)) size++
    return size
  }

  // How many come before a point of the page.
  before(container, offset) {
    const range = this.doc.createRange()
    range.setStart(container, offset)
    const found = this.nodes.find(({ node }) => node === container || range.comparePoint(node, 0) >= 0)
    if (!found) return this.total
    return found.start + (found.node === container ? this.count(container.data.slice(0, offset)) : 0)
  }

  of(range) {
    return [ this.before(range.startContainer, range.startOffset), this.before(range.endContainer, range.endOffset) ]
  }

  // The words between two counts. The end stays with its letter, before the space that follows.
  range(from, to = from + 1) {
    if (!this.total) return null
    const range = this.doc.createRange()
    range.setStart(...this.point(Math.min(Math.max(Math.floor(from), 0), this.total - 1)))
    const [ node, offset ] = this.point(Math.min(Math.max(Math.ceil(to) - 1, 0), this.total - 1))
    range.setEnd(node, offset + (node.data.codePointAt(offset) > 0xFFFF ? 2 : 1))
    return range
  }

  point(letter) {
    let [ low, high ] = [ 0, this.nodes.length - 1 ]
    while (low < high) {
      const middle = Math.ceil((low + high) / 2)
      if (this.nodes[middle].start <= letter) low = middle
      else high = middle - 1
    }
    const { node, start } = this.nodes[low]
    let left = letter - start
    let offset = 0
    for (const character of node.data) {
      if (!NOT_LETTERS.test(character) && left-- === 0) return [ node, offset ]
      offset += character.length
    }
    return [ node, node.length ]
  }
}
