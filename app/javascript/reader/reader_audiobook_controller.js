import { Controller } from "@hotwired/stimulus"
import { AttachedAudio } from "./attached_audio"
import { Letters } from "./letters"
import { MediaKeys } from "./media_keys"
import { Narration } from "./narration"
import { RATES } from "./reader_listen_controller"
import { drawBand } from "./sentence_band"

const BACK = 15
const FORWARD = 30
// After a page turned by hand, time to turn a few more before the audio goes there.
const SETTLE = 700
// How often a place is kept while the page does not turn.
const KEEP = 10_000
// Sentences that are not known tell nothing: the sleep timer hears from the audio this often.
const BEAT = 5000
const BAND = "listen"

// Plays the audiobook of a book (attached, or inside the EPUB) and keeps it on the page: the audio turns the pages, a page
// turned by hand moves the audio. Takes the place of the voice of the browser (reader-listen), and gives the sleep
// timer the same events. One place is kept for both: the locator of the page, with the time in its fragments ("t=81.5").
export default class extends Controller {
  static targets = [ "entry", "bar", "toggle", "estimate", "left", "chapters", "chapter", "rate", "slower", "faster", "notice", "estimateNote", "announcer" ]
  static values = { url: String, key: String, title: String, author: String, labels: Object, ready: Boolean }

  connect() {
    this.keydown = this.keydown.bind(this)
    this.quiet = () => this.playing && this.keep()
    document.addEventListener("keydown", this.keydown, true)
    addEventListener("pagehide", this.quiet)
  }

  disconnect() {
    this.closed = true
    document.removeEventListener("keydown", this.keydown, true)
    removeEventListener("pagehide", this.quiet)
    this.timeline?.close()
  }

  // The narration inside the file comes first: it knows its place. Without network an attached audiobook cannot
  // play, and the voice of the browser stays.
  async attach({ detail: { view } }) {
    this.view = view
    view.addEventListener("load", ({ detail: { doc } }) => doc.addEventListener("keydown", this.keydown, true))
    try {
      const source = Narration.in(view.book) ? await Narration.load(view) : this.urlValue && await AttachedAudio.load(this.urlValue, view)
      if (source && !this.closed) this.take(source)
    } catch (error) {
      console.error(error)
    }
    if (!this.source) this.entryTargets.forEach(entry => entry.remove())
  }

  take(source) {
    this.source = source
    // The time the book was left at.
    const { locations } = JSON.parse(this.element.dataset.readerResumeValue || "{}")
    this.saved = [ locations?.fragments ].flat().map(fragment => /^t=(\d+(?:\.\d+)?)$/.exec(fragment)?.[1]).filter(Boolean).map(Number)[0] ?? null
    this.timeline = source.timeline
    this.timeline.rate = this.rate
    this.timeline.addEventListener("tick", () => this.follow())
    this.timeline.addEventListener("ended", () => this.stop())
    this.timeline.addEventListener("error", () => this.refuse("failed"))
    this.keys = new MediaKeys({
      play: () => this.play(), pause: () => this.pause(), stop: () => this.stop(), previoustrack: () => this.back(), nexttrack: () => this.forward(),
      seekbackward: () => this.back(), seekforward: () => this.forward(), seekto: ({ seekTime }) => this.jump(seekTime)
    }, this.timeline.audio)
    this.dispatch("taken") // reader-listen leaves
    this.entryTargets.forEach(entry => { entry.hidden = false })
    this.listChapters()
    this.showRate()
    if (this.readyValue) this.opened()
  }

  // The first page is on screen.
  async opened() {
    while (!this.view.lastLocation && !this.closed) await new Promise(resolve => setTimeout(resolve, 50))
    if (this.closed) return
    this.time = this.timeOfPage() ?? 0
    this.open(true)
  }

  // ---- Controls ----

  toggle() { this.playing ? this.pause() : this.play() }

  async play() {
    if (!this.source || !this.view?.lastLocation) return

    clearTimeout(this.settling)
    this.open(true)
    if (this.time === undefined || !this.onPage(this.time)) this.time = this.timeOfPage()
    if (this.time === null) return this.refuse("silent")

    this.noticeTarget.hidden = true
    this.jumped = true
    const run = this.run = {}
    this.setPlaying(true)
    try {
      await this.timeline.seek(this.time)
      if (this.run !== run) return
      await this.timeline.play()
      this.follow()
    } catch (error) {
      if (this.run !== run || error.name === "AbortError") return
      // Refused outside a click, by a browser that waited for the file: the next press plays it.
      error.name === "NotAllowedError" ? this.pause() : this.refuse("failed")
    }
  }

  pause() {
    clearTimeout(this.settling)
    this.run = null
    if (!this.timeline) return
    this.timeline.pause()
    if (this.playing) this.keep()
    this.setPlaying(false)
  }

  stop() {
    this.pause()
    this.keys.stop()
    this.unmark()
    if (this.barTarget.contains(document.activeElement)) this.element.querySelector("main")?.focus({ preventScroll: true })
    this.open(false)
  }

  // The sleep timer: "Keep listening". It may be about the voice.
  resume() { if (this.source && !this.barTarget.hidden) this.play() }

  back() { this.jump(this.now - BACK) }
  forward() { this.jump(this.now + FORWARD) }
  goToChapter({ params: { start } }) { this.jump(start, { play: true }) }

  get now() { return this.playing && this.timeline.playing ? this.timeline.time : this.time ?? this.timeOfPage() ?? 0 }

  // Somewhere else in the audio: the page goes there too.
  async jump(time, { play = this.playing } = {}) {
    if (!this.source || !this.view.lastLocation) return
    clearTimeout(this.settling)
    this.time = Math.min(Math.max(0, time), this.timeline.duration - 0.1)
    this.jumped = true
    this.open(true)
    this.run = null
    this.timeline.pause()
    await this.point(this.time)
    if (play) return this.play()
    this.keep()
  }

  keydown(event) {
    if (!this.source || event.altKey || event.ctrlKey || event.metaKey || event.repeat || this.element.querySelector("dialog[open]")) return
    if (event.target.closest?.("input, textarea, select")) return

    const actions = { l: () => this.toggle() }
    if (!this.barTarget.hidden && event.shiftKey) Object.assign(actions, { ArrowLeft: () => this.back(), ArrowRight: () => this.forward() })
    const action = actions[event.key]
    if (!action) return
    event.preventDefault()
    action()
  }

  // ---- The page and the audio ----

  // With each tick of the audio.
  async follow() {
    if (!this.playing || this.following) return
    this.following = true
    try {
      this.time = this.timeline.time
      if (this.announce(this.source.at(this.time))) return this.pause()
      await this.point(this.time)
      if (this.playing && Date.now() - this.keptAt > KEEP) this.keep()
    } finally { this.following = false }
  }

  // Tells the sleep timer, at each sentence or every few seconds. True when it asks to stop.
  announce({ index, key, span }) {
    const about = `${index} ${key}`
    if (!this.jumped && (key === undefined ? Date.now() - this.announcedAt < BEAT : about === this.announced)) return false
    this.announced = about
    this.announcedAt = Date.now()
    const { doc } = this.contentOf(index) ?? {}
    const letters = doc?.body && Letters.of(doc)
    const range = letters && letters.range(span(doc)?.now ?? 0)
    const { tocItem } = this.view.getProgressOf(index, range || undefined)
    const event = this.dispatch("sentence", { prefix: "reader-listen", cancelable: true, detail: { tocItem, jumped: Boolean(this.jumped), volume: 1 } })
    this.jumped = false
    this.timeline.volume = event.detail.volume
    return event.defaultPrevented
  }

  // Brings the page of a moment, and marks its sentence when it is known.
  async point(time) {
    const spot = this.source.at(time)
    this.showPlace(spot, time)
    if (this.view.isFixedLayout) return this.pointFixed(spot)

    const { renderer } = this.view
    if (!this.contentOf(spot.index)) {
      await this.move(() => renderer.goTo({ index: spot.index, anchor: doc => this.cursor(spot, doc) ?? 0 }))
      if (!this.contentOf(spot.index)) return // The engine ignores a move while a page turns: with the next tick.
    } else if (!this.shows(spot)) {
      const cursor = this.cursor(spot, this.contentOf(spot.index).doc)
      if (cursor) await this.move(() => renderer.scrollToAnchor(cursor))
    }
    this.mark(spot)
  }

  // Pages laid out by the book: no text to follow, the book says how the element being read looks.
  async pointFixed({ index, id }) {
    if (this.active === `${index} ${id}`) return
    this.active = `${index} ${id}`
    await this.move(() => this.view.renderer.goTo({ index }))
    this.unmark()
    // ponytail: the first page of the spread that has the element; two pages with the same ids mark the left one.
    this.lit = this.view.renderer.getContents().map(({ doc }) => doc?.getElementById(id)).find(Boolean)
    this.lit?.classList.add(this.activeClass)
  }

  get activeClass() { return this.view.book.media?.activeClass || "-epub-media-overlay-active" }

  contentOf(index) { return this.view.renderer.getContents().find(content => content.index === index && content.doc?.body) }

  cursor(spot, doc) {
    const span = spot.span(doc)
    return span && Letters.of(doc).range(span.now)
  }

  shows(spot) {
    const content = this.contentOf(spot.index)
    const cursor = content && this.cursor(spot, content.doc)
    const { range } = this.view.lastLocation
    return Boolean(cursor && range) && range.isPointInRange(cursor.startContainer, cursor.startOffset)
  }

  onPage(time) {
    const spot = this.source.at(time)
    return this.view.isFixedLayout ? this.view.renderer.index === spot.index : this.shows(spot)
  }

  // Where to start on the page: where the audio was if it is still there (it was, when the book opens on a saved time), else
  // the first sentence of the page. null when nothing of the page is read aloud, nor after it.
  timeOfPage() {
    const { saved } = this
    this.saved = null
    return saved !== null && saved < this.timeline.duration && this.onPage(saved) ? saved : this.source.timeOf(this.view)
  }

  // Runs a move of the page that is ours, not the reader's.
  async move(action) {
    this.moving = true
    try { await action() } finally { this.moving = false }
  }

  // Before reading-progress saves it: the locator of the page gets the time of the audio.
  relocated({ detail: { locator, reason, held } }) {
    if (held) return this.lookAway()
    this.locator = locator
    if (!this.source || this.barTarget.hidden) return
    if (this.moving || reason === "anchor") return this.stamp()

    if (typeof this.time === "number" && this.onPage(this.time)) return this.stamp()
    // Turned by hand: the audio goes there.
    this.unmark()
    this.time = this.timeOfPage()
    this.stamp()
    if (this.time !== null) this.showPlace(this.source.at(this.time), this.time)
    if (!this.playing) return
    this.run = null
    this.timeline.pause()
    clearTimeout(this.settling)
    this.settling = setTimeout(() => this.play(), SETTLE)
  }

  // A search result or a note is shown, not read: the audio waits, and its place stays. Played from there, it reads that page.
  lookAway() {
    if (!this.source) return
    this.pause()
    this.unmark()
    this.time = undefined
    this.locator = null
  }

  stamp() {
    if (typeof this.time === "number") this.locator.locations.fragments = [ `t=${this.time.toFixed(1)}` ]
  }

  // Keeps the place without waiting for the page to turn.
  keep() {
    this.keptAt = Date.now()
    if (!this.locator || typeof this.time !== "number") return
    this.locator = { ...this.locator, locations: { ...this.locator.locations } }
    this.stamp()
    this.dispatch("place", { detail: { locator: this.locator } })
  }

  // ---- Speed ----

  get settings() {
    try { return this.kept ??= JSON.parse(localStorage.getItem(this.keyValue)) ?? {} } catch { return {} }
  }

  get rate() { return RATES.includes(this.settings.rate) ? this.settings.rate : 1 }

  slower() { this.changeRate(-1) }
  faster() { this.changeRate(1) }

  changeRate(direction) {
    this.kept = { rate: RATES[RATES.indexOf(this.rate) + direction] ?? this.rate }
    try { localStorage.setItem(this.keyValue, JSON.stringify(this.kept)) } catch { /* private window: for this page only */ }
    this.timeline.rate = this.rate
    this.showRate()
  }

  // ---- What is shown ----

  open(shown) {
    this.barTarget.hidden = !shown
    const footer = this.barTarget.closest("footer")
    footer.toggleAttribute("data-listening", shown)
    footer.toggleAttribute("data-audiobook", shown)
    this.leftTarget.hidden = !shown
    if (!shown) this.estimateTarget.hidden = true
    else if (typeof this.time === "number") this.showPlace(this.source.at(this.time), this.time)
  }

  setPlaying(playing) {
    if (playing) this.keys.play({ title: this.titleValue, artist: this.authorValue })
    else this.keys.pause()
    if (this.playing === playing) return

    this.playing = playing
    const label = this.labelsValue[playing ? "pause" : "play"]
    for (const toggle of this.toggleTargets) {
      toggle.setAttribute("aria-label", label)
      toggle.toggleAttribute("data-playing", playing)
    }
    this.entryTargets.forEach(entry => entry.setAttribute("aria-pressed", playing))
    // A screen reader would say each new page over the audio.
    this.announcerTarget.setAttribute("aria-live", playing ? "off" : "polite")
    if (playing) this.keptAt = Date.now()
    this.dispatch("state", { prefix: "reader-listen", detail: { playing } })
  }

  mark({ index, key, span }) {
    const { doc, overlayer } = this.contentOf(index) ?? {}
    if (!overlayer) return
    const about = key === undefined ? null : `${index} ${key}`
    if (this.marked === about && this.overlayer === overlayer) return

    this.unmark()
    const { from, to } = (about && span(doc)) || {}
    if (!(to > from)) return
    const range = Letters.of(doc).range(from, to)
    this.marked = about
    this.overlayer = overlayer
    overlayer.add(BAND, { getClientRects: () => [] }, () => drawBand(range.getClientRects())) // A click goes through to the highlight under it.
  }

  unmark() {
    this.overlayer?.remove(BAND)
    this.lit?.classList.remove(this.activeClass)
    this.overlayer = this.marked = this.lit = null
  }

  showPlace({ exact }, time) {
    this.estimateTarget.hidden = exact
    this.estimateNoteTarget.hidden = exact
    const { chapters, timeline } = this.source
    const at = chapters.findLastIndex(({ start }) => start <= time)
    const end = chapters[at + 1]?.start ?? timeline.duration
    const minutes = Math.max(1, Math.ceil((end - time) / 60 / this.rate))
    const { chapter, book, long } = this.labelsValue.left
    const length = minutes < 60 ? `${minutes} min` : long.replace("{hours}", Math.floor(minutes / 60)).replace("{minutes}", minutes % 60)
    this.leftTarget.textContent = (chapters.length > 1 ? chapter : book).replace("{time}", length)
    if (this.current === at) return
    this.current = at
    this.chapterTargets.forEach((button, index) => index === at ? button.setAttribute("aria-current", "true") : button.removeAttribute("aria-current"))
  }

  listChapters() {
    const { chapters, timeline } = this.source
    this.chaptersTarget.append(...chapters.map(({ title, start }, index) => {
      const row = this.chaptersTarget.querySelector("template").content.firstElementChild.cloneNode(true)
      const button = row.querySelector("button")
      button.dataset.readerAudiobookStartParam = start
      const [ name, length ] = button.querySelectorAll("[data-slot]")
      name.textContent = title || this.labelsValue.chapter.replace("{number}", index + 1)
      const minutes = Math.max(1, Math.round(((chapters[index + 1]?.start ?? timeline.duration) - start) / 60))
      length.textContent = `${minutes} min`
      return row
    }))
  }

  showRate() {
    this.rateTarget.textContent = `${this.rate.toLocaleString(document.documentElement.lang)}×`
    this.slowerTarget.disabled = this.rate === RATES[0]
    this.fasterTarget.disabled = this.rate === RATES.at(-1)
  }

  // Cannot play: the sheet says why, and has the chapters to go somewhere else.
  refuse(reason) {
    this.pause()
    this.noticeTarget.lastElementChild.textContent = this.labelsValue[reason]
    this.noticeTarget.hidden = false
    this.dispatch("open-panel", { prefix: "reader", detail: { panel: "audiobook_options" } })
  }
}
