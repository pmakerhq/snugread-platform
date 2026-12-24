import { Controller } from "@hotwired/stimulus"

const flatten = items => items.flatMap(item => [ item, ...flatten(item.subitems ?? []) ])
const lengthTo = (doc, node) => {
  const range = doc.createRange()
  range.setStart(doc.body, 0)
  node ? range.setEndBefore(node) : range.setEndAfter(doc.body.lastChild ?? doc.body)
  return range.toString().length
}

// Time left in the chapter, from the minutes the whole book takes this reader (ReadingPace): works without
// network. A chapter is an entry of the table of contents, as in the footer; without one, time left in the book.
// Dispatches `reader-pace:left` (`{ minutes }`) for the sleep timer.
export default class extends Controller {
  static values = { minutes: Number, labels: Object }

  attach({ detail: { view } }) { this.view = view }

  async update({ detail: { locator, tocItem } }) {
    const [ content ] = this.view.renderer.getContents()
    const starts = this.view.getSectionFractions()
    // The top of the page: what is on it is still to be read.
    const place = starts[content.index] + locator.locations.progression * (starts[content.index + 1] - starts[content.index])
    const latest = this.latest = {}
    const end = await this.chapterEnd(content, tocItem, starts)
    if (this.latest !== latest) return

    const minutes = Math.max(1, Math.ceil((end - place) * this.minutesValue))
    this.element.textContent = this.label(minutes)
    this.element.hidden = false
    this.dispatch("left", { detail: { minutes } })
  }

  // As a share of the book: where the next entry starts, in a later section or further down this one.
  async chapterEnd({ index, doc }, tocItem, starts) {
    const { book } = this.view
    const items = this.items ??= flatten(book.toc ?? [])
    if (!items.length) return 1

    for (const { href } of items.slice(items.indexOf(tocItem) + 1)) {
      if (!href) continue
      const [ id, fragment ] = await book.splitTOCHref(href) ?? []
      const next = book.sections.findIndex(section => section.id === id)
      if (next > index) return starts[next]
      const heading = next === index && fragment && book.getTOCFragment(doc, fragment)
      if (heading) return starts[index] + lengthTo(doc, heading) / lengthTo(doc) * (starts[index + 1] - starts[index])
    }
    return 1
  }

  label(minutes) {
    const { chapter, book, long } = this.labelsValue
    const time = minutes < 60 ? `${minutes} min` : long.replace("{hours}", Math.floor(minutes / 60)).replace("{minutes}", minutes % 60)
    return (this.items.length ? chapter : book).replace("{time}", time)
  }
}
