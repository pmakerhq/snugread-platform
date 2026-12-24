import { Controller } from "@hotwired/stimulus"

const MINUTE = 60_000
const TICK = 5000
// The page dims over the last minutes.
const DIMMING = 5
// The most that leaves muted text and links at 4.5:1 in the three themes (docs/design-system/components/Listen.md).
const DIMMEST = 0.2
const QUIETEST = 0.3
const EPSILON = 0.001

// Sleep timer: until the end of the chapter or for some minutes. The page dims slowly, the voice lowers, ends its
// sentence and stops, and a card offers the bookmark. The end is a time of day, not a count: right after the
// device slept. Works in every reader; what the voice does comes from the events of reader-listen.
export default class extends Controller {
  static targets = [ "chapter", "running", "until", "dim", "card", "keep", "bookmark", "marked", "announcer" ]
  static values = { labels: Object }

  connect() {
    this.playing = false
    this.until = this.chapter = null
  }

  disconnect() { clearInterval(this.timer) }

  // ---- The timer ----

  set({ params: { minutes } }) {
    this.keep({ resume: false })
    this.until = minutes ? Date.now() + minutes * MINUTE : null
    this.chapter = minutes ? null : { item: this.tocItem }
    this.timer = setInterval(() => this.tick(), TICK)
    this.tick()
    this.announcerTarget.textContent = this.untilTarget.textContent
  }

  off() {
    clearInterval(this.timer)
    this.until = this.chapter = null
    this.dim(0)
    this.show()
  }

  get on() { return Boolean(this.until || this.chapter) }
  get minutesLeft() { return this.until ? (this.until - Date.now()) / MINUTE : this.chapterMinutes ?? Infinity }
  get over() { return this.until !== null && Date.now() >= this.until }

  tick() {
    if (!this.on) return
    // The voice ends its sentence first.
    if (this.over && !this.playing) return this.finish()
    this.dim(1 - this.minutesLeft / DIMMING)
    this.show()
  }

  finish() {
    this.resumes = this.playing
    this.off()
    this.dim(1)
    this.keepTarget.textContent = this.labelsValue[this.resumes ? "listen" : "read"]
    this.bookmarkTarget.hidden = document.querySelector("[data-reader-bookmark-target~=button]")?.ariaPressed === "true"
    this.markedTarget.hidden = true
    this.cardTarget.hidden = false
    this.announcerTarget.textContent = this.labelsValue.stop
  }

  // Goes on: the button, or a page turned.
  keep({ resume = true } = {}) {
    if (!this.cardTarget.hidden && resume && this.resumes) this.dispatch("resume")
    this.cardTarget.hidden = true
    this.announcerTarget.textContent = ""
    this.off()
  }

  bookmark() {
    this.dispatch("toggle-bookmark", { prefix: "reader" })
    this.bookmarkTarget.hidden = true
    this.markedTarget.hidden = false
  }

  // ---- What the reader does ----

  relocated({ detail: { locator, tocItem, span = 0, reason, held } }) {
    // A search result or a note is shown, not read: it ends no chapter.
    if (held) return this.cardTarget.hidden || this.keep({ resume: false })
    const last = this.page
    // The engine may lay out a new section before it says how it came there.
    if (reason === "anchor" && last?.href !== locator.href) return
    const { progression = 0, totalProgression: end = 0 } = locator.locations ?? {}
    this.page = { href: locator.href, end, progression, bottom: progression + span }
    // Laid out again, or turned by the voice.
    if (this.playing || reason === "anchor") return

    this.tocItem = tocItem
    if (!this.cardTarget.hidden && (last?.end !== end || last.progression !== progression)) this.keep({ resume: false })
    if (!this.chapter || this.chapter.item === tocItem) return
    // Jumped, or went back: the chapter to end is the one on screen.
    this.follows(last) ? this.finish() : this.chapter.item = tocItem
  }

  // The page on screen comes right after the last one: turned or scrolled, not jumped.
  follows(last) {
    const { href, end, progression } = this.page
    if (!last || end < last.end) return false
    return href === last.href ? progression <= last.bottom + EPSILON : progression < EPSILON && last.bottom > 1 - EPSILON
  }

  sentence(event) {
    const { tocItem, jumped } = event.detail
    this.tocItem = tocItem
    if (this.chapter && jumped) this.chapter.item = tocItem
    if (this.over || (this.chapter && this.chapter.item !== tocItem)) {
      this.finish()
      event.preventDefault()
    } else if (this.until) {
      event.detail.volume = Math.max(QUIETEST, Math.min(1, this.minutesLeft))
    }
  }

  listening({ detail: { playing } }) {
    this.playing = playing
    if (playing && !this.cardTarget.hidden) this.keep({ resume: false })
    else this.tick()
  }

  // A book without contents has no chapter to end.
  contents({ detail: { toc } }) { this.chapterTarget.hidden = !toc.length }

  left({ detail: { minutes } }) {
    this.chapterMinutes = minutes
    if (this.chapter) this.tick()
  }

  // ---- What is shown ----

  dim(share) {
    const { style } = this.dimTarget
    style.transitionDuration = share > 0 && share < 1 ? `${2 * TICK}ms` : ""
    style.opacity = DIMMEST * Math.min(1, Math.max(0, share))
  }

  // `[data-sleep-left]` holds the time in the row of Tools and next to the position, wherever the page puts it.
  show() {
    const left = !this.on ? "" : this.chapter ? this.labelsValue.chapter : `${Math.max(1, Math.ceil(this.minutesLeft))} min`
    document.querySelectorAll("[data-sleep-left]").forEach(element => { element.textContent = left })
    document.querySelectorAll("[data-sleep-chip]").forEach(chip => {
      chip.hidden = !left
      chip.lastElementChild.classList.toggle("sr-sr-only", Boolean(this.chapter))
    })
    this.runningTarget.hidden = !left
    this.untilTarget.textContent = this.chapter ? this.labelsValue.untilChapter : this.labelsValue.untilTime.replace("{time}", left)
  }
}
