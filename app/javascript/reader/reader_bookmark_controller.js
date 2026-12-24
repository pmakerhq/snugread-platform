import { Controller } from "@hotwired/stimulus"
import { credentials, isKept, userId } from "../offline/page"
import { book } from "../offline/reader"
import { changesFor, submit, uuid } from "../offline/outbox"

// Float noise tolerance when comparing positions inside a section.
const EPSILON = 1e-6

// Bookmark toggle of the reader toolbar. Knows the current locator from `reader:relocate`, reads the
// saved bookmarks from the list items of the panel (each carries its locator). The list changes at once; the change is sent,
// or waits on this device without network, and the server's list replaces this one when it answers. The button state
// follows the list: "pressed" means a bookmark sits on the current page.
export default class extends Controller {
  static targets = [ "button", "item", "pending", "none" ]
  static values = { url: String }

  connect() {
    this.showChanges().catch(console.error)
    // The delete button of the panel is a form: Turbo reports that it could not send it.
    this.unsent = event => {
      const item = event.target.closest?.("[data-reader-bookmark-target='item']")
      if (!item || !event.target.querySelector?.("[name=_method][value=delete]")) return
      event.preventDefault()
      this.remove(item)
    }
    this.element.addEventListener("turbo:fetch-request-error", this.unsent)
  }

  disconnect() {
    this.element.removeEventListener("turbo:fetch-request-error", this.unsent)
  }

  // What was changed without network is not in this page yet.
  async showChanges() {
    const changes = (await changesFor(userId(), book, "bookmark")).filter(({ sent }) => !sent || isKept())
    for (const { method, ref, body } of changes) {
      const item = this.itemTargets.find(({ dataset }) => this.reference(dataset.url) === ref)
      if (method === "DELETE") this.drop(item)
      else if (!item) this.insert(ref, body.locator)
    }
  }

  relocated({ detail: { locator, span, positions } }) {
    this.locator = locator
    this.span = span ?? 0
    this.positions = positions ?? [ locator.locations?.position ]
    this.refresh()
  }

  itemTargetConnected() { this.refresh() }
  itemTargetDisconnected() { this.refresh() }

  toggle() {
    if (!this.locator) return
    const marked = this.bookmarksHere()
    if (marked.length) marked.forEach(item => this.remove(item))
    else this.add(this.locator)
  }

  add(locator) {
    const ref = uuid()
    this.insert(ref, locator)
    return this.send({ method: "POST", ref, path: this.urlValue, body: { locator } })
  }

  removePending({ currentTarget }) {
    return this.remove(currentTarget.closest("[data-url]"))
  }

  remove(item) {
    const { url } = item.dataset
    this.drop(item)
    return this.send({ method: "DELETE", ref: this.reference(url), path: url })
  }

  async send(change) {
    this.sending = (this.sending ?? 0) + 1
    const { status } = await submit({ book, kind: "bookmark", ...change }, credentials())
    this.sending--
    // The answer to the last change: an earlier one does not know it yet.
    if (status !== "queued" && !this.sending) this.list.src = `${this.urlValue}?at=${Date.now()}`
  }

  // ---- The list, before the server gives its own ----

  get list() { return this.element.querySelector("turbo-frame#bookmarks") }

  reference(url) { return url.split("/").at(-1) }

  insert(ref, locator) {
    const { title, locations = {} } = locator
    const percent = typeof locations.totalProgression === "number" ? `${Math.round(locations.totalProgression * 100)}%` : ""
    const fragment = this.pendingTarget.content.cloneNode(true)
    const item = fragment.querySelector("li")
    item.dataset.locator = JSON.stringify(locator)
    item.dataset.url = `${this.urlValue}/${ref}`
    const page = locations.position && item.dataset.page.replace("{page}", locations.position)
    item.querySelector("[data-label]").textContent = title?.trim() || page || percent
    const list = this.list.querySelector("ul")
    if (list) list.append(item)
    else this.list.replaceChildren(fragment)
  }

  drop(item) {
    item?.remove()
    if (!this.itemTargets.some(target => target !== item)) this.list.replaceChildren(this.noneTarget.content.cloneNode(true))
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
