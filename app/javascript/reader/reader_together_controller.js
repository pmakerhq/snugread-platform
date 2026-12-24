import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The position is saved at most 5 seconds after a page is turned (reading-progress): the server is asked after that.
const SAVED = 6000

// "Reading together" in the reader. The server decides what may be seen from the saved position, so this only asks
// again: at the end of a chapter, at a stopping point, when the panel opens, and when the server says that something
// changed. It asks as often whether or not there is anything, so nothing can be read from its requests.
export default class extends Controller {
  static targets = [ "frame", "error", "cue", "arrived" ]
  static values = { url: String, seen: String, chapters: Boolean }

  connect() {
    this.stops = new Map()
    // The reader page itself is never refreshed: only this panel.
    this.refresh = Turbo.StreamActions.refresh
    Turbo.StreamActions.refresh = () => this.reload()
    this.element.addEventListener("close", this.closed)
  }

  disconnect() {
    Turbo.StreamActions.refresh = this.refresh
    this.element.removeEventListener("close", this.closed)
    clearTimeout(this.timer)
    this.line?.remove()
  }

  open() {
    this.opened = true
    this.load()
  }

  closed = () => { this.opened = false }

  load() {
    this.errorTarget.hidden = true
    this.frameTarget.hidden = false
    if (this.frameTarget.src?.endsWith(this.urlValue)) return this.frameTarget.reload()

    this.frameTarget.src = this.urlValue
  }

  // Not while a form is being filled in.
  reload() {
    if (!this.frameTarget.querySelector("[data-hold]")) this.load()
  }

  relocated({ detail: { locator, held } }) {
    if (held) return
    const { href, locations } = locator
    const at = locations?.totalProgression ?? 0
    const chapter = this.chaptersValue && this.href !== undefined && href !== this.href
    const arrived = [ ...this.stops ].some(([ , { stop, reached } ]) => !reached && at >= stop - 0.0001)
    this.href = href
    if (!chapter && !arrived) return

    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.reload(), SAVED)
  }

  loaded({ target }) {
    if (target !== this.frameTarget) return

    // What had the focus was replaced: the keyboard goes on from here.
    if (this.opened && document.activeElement === document.body) this.frameTarget.focus()
    this.arrive()
    this.cueNotes()
  }

  // Someone who was already there is not told again.
  arrive() {
    const goals = [ ...this.frameTarget.querySelectorAll("[data-stop]") ]
    const now = new Map(goals.map(({ id, dataset }) => [ id, { stop: Number(dataset.stop), reached: dataset.reached === "true" } ]))
    if (goals.length || !this.frameTarget.querySelector("[data-hold]")) {
      const arrived = [ ...now ].some(([ id, { reached } ]) => reached && this.stops.get(id)?.reached === false)
      if (arrived) document.getElementById("toasts").append(this.arrivedTarget.content.cloneNode(true))
      this.stops = now
    }
  }

  // ---- "Camille left a note", in place of the chapter at the foot of the page, until the panel is opened ----

  cueNotes() {
    const notes = [ ...this.frameTarget.querySelectorAll("[data-note]") ]
    if (this.opened) this.seen = notes.map(({ dataset }) => dataset.note)
    const unseen = notes.filter(({ dataset }) => !this.seen.includes(dataset.note))
    this.say(unseen.length > 1 ? unseen[0].parentElement.dataset.many : unseen[0]?.dataset.cue)
  }

  say(text) {
    const chapter = document.querySelector("[data-reader-target='footChapter']")
    if (!chapter) return
    if (text && !this.line) {
      this.line = this.cueTarget.content.firstElementChild.cloneNode(true)
      this.line.addEventListener("click", () => this.dispatch("open-panel", { prefix: "reader", detail: { panel: this.element.id } }))
      chapter.before(this.line)
    }
    if (this.line) {
      this.line.hidden = !text
      this.line.lastElementChild.textContent = text ?? ""
    }
    chapter.hidden = Boolean(text)
    const status = document.getElementById("together_status")
    if (status.textContent !== (text ?? "")) status.textContent = text ?? ""
  }

  get seen() {
    try { return JSON.parse(localStorage.getItem(this.seenValue)) ?? [] } catch { return [] }
  }

  set seen(ids) {
    try { localStorage.setItem(this.seenValue, JSON.stringify(ids)) } catch { /* private browsing: said again next time */ }
  }

  // Shown, not read: the position stays where it is, or the notes read past since would go.
  jump(event) {
    event.preventDefault()
    this.element.close()
    this.dispatch("jump")
    this.dispatch("peek", { prefix: "reader", detail: { locator: event.params.locator } })
  }

  // Without network: what others wrote is never kept on the device.
  failed(event) {
    event.preventDefault()
    this.frameTarget.hidden = true
    this.errorTarget.hidden = false
  }
}
