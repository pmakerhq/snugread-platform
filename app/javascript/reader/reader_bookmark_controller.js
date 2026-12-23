import { Controller } from "@hotwired/stimulus"
import { destroy, post } from "@rails/request.js"

// Float noise tolerance when comparing positions inside a section.
const EPSILON = 1e-6

// Bookmark toggle of the reader toolbar. Knows the current locator from `reader:relocate`, reads the
// saved bookmarks from the list items of the panel (each carries its locator), and creates or deletes
// through Turbo Stream requests. The button state follows the list: "pressed" means a bookmark sits on
// the current page.
export default class extends Controller {
  static targets = [ "button", "item" ]
  static values = { url: String }

  relocated({ detail: { locator, span, positions } }) {
    this.locator = locator
    this.span = span ?? 0
    this.positions = positions ?? [ locator.locations?.position ]
    this.refresh()
  }

  itemTargetConnected() { this.refresh() }
  itemTargetDisconnected() { this.refresh() }

  async toggle() {
    if (!this.locator || this.busy) return

    this.busy = true
    const marked = this.bookmarksHere()
    this.buttonTarget.setAttribute("aria-pressed", String(marked.length === 0))
    try {
      const responses = marked.length
        ? await Promise.all(marked.map(item => destroy(item.dataset.url, { responseKind: "turbo-stream" })))
        : [ await post(this.urlValue, { body: JSON.stringify({ locator: this.locator }), contentType: "application/json", responseKind: "turbo-stream" }) ]
      if (!responses.every(response => response.ok)) this.refresh()
    } catch {
      this.refresh()
    } finally {
      this.busy = false
    }
  }

  // A bookmark of the panel was chosen: ask the reader to open it.
  jump(event) {
    event.preventDefault()
    const locator = JSON.parse(event.currentTarget.closest("[data-locator]").dataset.locator)
    this.dispatch("goto", { detail: { locator } })
  }

  refresh() {
    if (!this.hasButtonTarget) return
    this.buttonTarget.disabled = !this.locator
    this.buttonTarget.setAttribute("aria-pressed", String(this.bookmarksHere().length > 0))
  }

  bookmarksHere() {
    return this.locator ? this.itemTargets.filter(item => this.onCurrentPage(JSON.parse(item.dataset.locator))) : []
  }

  // Reflowable books: same CFI, or the saved spot lies within the page the engine reports (a page is
  // `span` of the section, so a bookmark survives a change of font size). Page-based books: one of the pages on
  // screen (two facing pages of a comic).
  onCurrentPage(saved) {
    const here = this.locator.locations ?? {}
    const there = saved.locations ?? {}
    if (here.cfi || there.cfi) {
      if (here.cfi && here.cfi === there.cfi) return true
      if (saved.href !== this.locator.href || typeof there.progression !== "number" || typeof here.progression !== "number") return false
      return there.progression >= here.progression - EPSILON && there.progression < here.progression + this.span - EPSILON
    }
    return Number.isInteger(there.position) && this.positions.includes(there.position)
  }
}
