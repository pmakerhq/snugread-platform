import { Controller } from "@hotwired/stimulus"
import { MediaKeys } from "./media_keys"
import { drawBand } from "./sentence_band"
import { Sentences, canonicalLanguage, spokenText } from "./sentences"
import { Speaker } from "./speaker"
import { voiceFor, voicesFor, voicesReady, languageOf } from "./voices"

export const RATES = [ 0.6, 0.75, 0.9, 1, 1.15, 1.3, 1.5, 1.75, 2 ]
// After a page turned by hand, time to turn a few more before the voice goes on.
const SETTLE = 700
const BAND = "listen"

const wait = time => new Promise(resolve => setTimeout(resolve, time))

// Reads the book aloud with the voices of the browser, from the first full sentence of the page: the sentence is
// marked, the page follows. Voice and page are one place: turning the page by hand moves the voice there.
//
// Two events for other features: `reader-listen:sentence` before each sentence (`{ tocItem, jumped, volume }`, volume
// can be changed, preventDefault pauses before it) and `reader-listen:state` (`{ playing }`).
export default class extends Controller {
  static targets = [ "entry", "bar", "toggle", "online", "voice", "voiceField", "rate", "slower", "faster", "notice", "onlineNote", "announcer" ]
  static values = { key: String, language: String, title: String, author: String, labels: Object }

  connect() {
    if (!("speechSynthesis" in window)) return this.leave()

    this.speaker = new Speaker()
    this.keys = new MediaKeys({
      play: () => this.play(), pause: () => this.pause(), stop: () => this.stop(), previoustrack: () => this.back(), nexttrack: () => this.forward()
    })
    this.keydown = this.keydown.bind(this)
    this.listVoices = () => this.showOptions()
    this.quiet = () => this.pause()
    document.addEventListener("keydown", this.keydown, true)
    speechSynthesis.addEventListener?.("voiceschanged", this.listVoices)
    addEventListener("pagehide", this.quiet)
    speechSynthesis.getVoices() // Chrome starts loading the list when asked.
  }

  disconnect() {
    if (!this.speaker) return
    this.stop()
    document.removeEventListener("keydown", this.keydown, true)
    speechSynthesis.removeEventListener?.("voiceschanged", this.listVoices)
    removeEventListener("pagehide", this.quiet)
  }

  attach({ detail: { view } }) {
    this.view = view
    if (this.speaker) view.addEventListener("load", ({ detail: { doc } }) => doc.addEventListener("keydown", this.keydown, true))
  }

  // Pages laid out by the book itself have no text flow to follow.
  layout({ detail: { fixed } }) {
    if (fixed) this.leave()
  }

  // Also when the book has a real narrator (reader-audiobook): one player, one key.
  leave() {
    this.disconnect()
    this.speaker = null
    this.entryTargets.forEach(entry => entry.remove())
  }

  // ---- Controls ----

  toggle() { this.playing ? this.pause() : this.play() }

  async play() {
    if (!this.view?.lastLocation || !this.speaker) return

    clearTimeout(this.settling)
    const run = this.run = {}
    this.open(true)
    this.setPlaying(true)
    if (!speechSynthesis.getVoices().length) await voicesReady()
    while (this.loading && this.run === run) await wait(100)
    if (this.run !== run) return

    if (!this.sentence) this.jumped = true
    const sentence = this.sentence ?? this.firstOfPage() ?? await this.nextSection()
    if (this.run === run) await this.read(sentence, run)
  }

  pause() {
    clearTimeout(this.settling)
    this.run = null
    this.speaker.stop()
    this.setPlaying(false)
  }

  stop() {
    this.pause()
    this.keys.stop()
    this.forget()
    if (this.barTarget.contains(document.activeElement)) this.element.querySelector("main")?.focus({ preventScroll: true })
    this.open(false)
  }

  back() { this.step(() => this.sentences.previous()) }
  forward() { this.step(async () => this.sentences.next() ?? await this.nextSection()) }

  async step(move) {
    if (!this.view || this.barTarget.hidden) return
    const { playing } = this
    clearTimeout(this.settling)
    const run = this.run = {}
    this.speaker.stop()
    while (this.loading && this.run === run) await wait(100)
    if (this.run !== run) return
    const sentence = this.sentence ? await move() : this.firstOfPage() ?? await this.nextSection()
    if (this.run !== run) return
    if (playing) return this.read(sentence, run)

    this.run = null
    if (sentence) await this.point(sentence)
  }

  keydown(event) {
    if (event.altKey || event.ctrlKey || event.metaKey || event.repeat || this.element.querySelector("dialog[open]")) return
    if (event.target.closest?.("input, textarea, select")) return

    const actions = { l: () => this.toggle() }
    if (!this.barTarget.hidden && event.shiftKey) Object.assign(actions, { ArrowLeft: () => this.back(), ArrowRight: () => this.forward() })
    const action = actions[event.key]
    if (!action) return
    event.preventDefault()
    action()
  }

  // ---- Reading ----

  async read(sentence, run) {
    while (sentence) {
      const { tocItem } = this.view.getProgressOf(this.index, sentence.range)
      const announced = this.dispatch("sentence", { cancelable: true, detail: { tocItem, jumped: this.jumped, volume: 1 } })
      this.jumped = false
      this.sentence = sentence
      if (announced.defaultPrevented) return this.pause()

      const voice = this.voiceOf(sentence)
      if (!voice) return this.refuse()

      const turn = await this.point(sentence)
      if (this.run !== run) return
      this.onlineTarget.hidden = voice.localService
      const outcome = await this.speaker.say(sentence.text, { voice, rate: this.rate, volume: announced.detail.volume, onWord: turn })
      if (this.run !== run) return
      if (outcome === "stopped") return this.pause()
      if (outcome === "failed") return this.refuse(voice)

      sentence = this.sentences.next() ?? await this.nextSection()
      if (this.run !== run) return
    }
    this.stop() // The end of the book.
  }

  // Marks a sentence and brings its page. Gives what to call with each word, for a sentence that ends on the next
  // page: without the word events (Safari, online voices), that page comes with the next sentence.
  async point(sentence) {
    this.sentence = sentence
    const { range } = sentence
    this.overlayer?.add(BAND, { getClientRects: () => [] }, () => drawBand(range.getClientRects())) // No rectangle: a click goes through to the highlight under it.
    if (!this.shows(range)) await this.move(() => this.view.renderer.scrollToAnchor(range))
    const page = this.view.lastLocation.range
    if (page.isPointInRange(range.endContainer, range.endOffset) || !page.isPointInRange(range.startContainer, range.startOffset)) return null

    const seen = range.cloneRange()
    seen.setEnd(page.endContainer, page.endOffset)
    const rest = range.cloneRange()
    rest.setStart(page.endContainer, page.endOffset)
    let after = spokenText(seen).length
    return at => {
      if (at <= after) return
      after = Infinity
      this.move(() => this.view.renderer.scrollToAnchor(rest))
    }
  }

  // Runs a move of the page that is ours, not the reader's.
  async move(action) {
    this.moving = true
    try { await action() } finally { this.moving = false }
  }

  relocated({ detail: { reason, held } }) {
    if (this.moving || reason === "anchor" || !this.speaker || this.barTarget.hidden) return

    this.forget()
    // A search result or a note is shown, not read: the voice would take it for the reading position.
    if (held) return this.pause()
    if (!this.playing) return
    this.run = null
    this.speaker.stop()
    clearTimeout(this.settling)
    this.settling = setTimeout(() => this.play(), SETTLE)
  }

  // Leaves the sentence: the next one is the first of the page.
  forget() {
    this.sentence = null
    this.overlayer?.remove(BAND)
  }

  get content() { return this.view?.renderer.getContents()[0] }
  get index() { return this.content.index }
  // A section that is not there yet looks like one without text, which the voice would skip.
  get loading() { return !this.content?.doc?.contains(this.view.lastLocation.range.startContainer) }
  get overlayer() { return this.content?.overlayer }

  split() {
    const { doc } = this.content
    if (this.sentences?.doc !== doc) this.sentences = new Sentences(doc, this.bookLanguage)
  }

  firstOfPage() {
    this.split()
    const page = this.view.lastLocation.range
    let sentence = this.sentences.from(page)
    while (sentence && !this.shows(sentence.range) && page.isPointInRange(sentence.range.startContainer, sentence.range.startOffset)) sentence = this.sentences.next()
    return sentence
  }

  // Whether a range starts on the page on screen. The range the engine gives for the page starts too early when a wide
  // line of a page before runs over this one.
  shows(range) {
    const start = [ ...range.getClientRects() ].find(({ width, height }) => width && height)
    if (!start) return true
    const frame = this.content.doc.defaultView.frameElement.getBoundingClientRect()
    const page = this.view.getBoundingClientRect()
    const [ x, y ] = [ frame.left + start.left, frame.top + start.top ]
    return x >= page.left - 1 && x < page.right && y >= page.top - 1 && y < page.bottom
  }

  // The first sentence of the next section that has one, null at the end of the book.
  async nextSection() {
    const { sections } = this.view.book
    while (sections.slice(this.index + 1).some(({ linear }) => linear !== "no")) {
      const { index } = this
      await this.move(() => this.view.renderer.nextSection())
      // The engine ignores a move while a page is turning.
      if (this.index === index) await wait(200)
      else {
        this.split()
        const sentence = this.sentences.next()
        if (sentence) return sentence
      }
    }
    return null
  }

  // ---- Voice and speed ----

  get settings() {
    try { return this.saved ??= JSON.parse(localStorage.getItem(this.keyValue)) ?? {} } catch { return {} }
  }

  // On this device and for this user: another device has other voices, another user did not choose an online one.
  set settings(changes) {
    this.saved = { ...this.settings, ...changes }
    try { localStorage.setItem(this.keyValue, JSON.stringify(this.saved)) } catch { /* private window: for this page only */ }
  }

  get rate() { return RATES.includes(this.settings.rate) ? this.settings.rate : 1 }

  // A book that does not say its language is most likely in the reader's.
  get bookLanguage() { return canonicalLanguage(this.languageValue) ?? document.documentElement.lang }
  get language() { return this.sentences?.doc.documentElement.lang ?? this.bookLanguage }

  // A sentence in another language gets its own voice when the device has one, else the voice of the book.
  voiceOf({ lang }) {
    const chosen = this.settings.voices ?? {}
    return voiceFor(lang, chosen[languageOf(lang)]) ?? voiceFor(this.language, chosen[languageOf(this.language)])
  }

  chooseVoice() {
    this.settings = { voices: { ...this.settings.voices, [languageOf(this.language)]: this.voiceTarget.value } }
    this.changed()
  }

  slower() { this.changeRate(-1) }
  faster() { this.changeRate(1) }

  changeRate(direction) {
    this.settings = { rate: RATES[RATES.indexOf(this.rate) + direction] ?? this.rate }
    this.changed()
  }

  // Heard at once: the sentence starts again.
  changed() {
    this.showOptions()
    if (this.playing) this.play()
  }

  // ---- What is shown ----

  open(shown) {
    this.barTarget.hidden = !shown
    this.barTarget.closest("footer").toggleAttribute("data-listening", shown)
    if (shown) this.split()
    else this.onlineTarget.hidden = true
    this.showOptions()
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
    // A screen reader would say each new page over the voice.
    this.announcerTarget.setAttribute("aria-live", playing ? "off" : "polite")
    this.dispatch("state", { detail: { playing } })
  }

  showOptions() {
    const voices = voicesFor(this.language)
    const voice = voiceFor(this.language, this.settings.voices?.[languageOf(this.language)])
    const group = (label, list) => {
      const element = Object.assign(document.createElement("optgroup"), { label })
      element.append(...list.map(({ name, voiceURI }) => new Option(name, voiceURI)))
      return element
    }
    const groups = [ [ this.labelsValue.device, voices.filter(({ localService }) => localService) ], [ this.labelsValue.online, voices.filter(({ localService }) => !localService) ] ]
    this.voiceTarget.replaceChildren(...groups.filter(([ , list ]) => list.length).map(([ label, list ]) => group(label, list)))
    // Nothing selected when the device has none: an online voice is the reader's own choice.
    if (voice) this.voiceTarget.value = voice.voiceURI
    else this.voiceTarget.prepend(new Option(this.labelsValue.choose, "", true, true))
    this.voiceFieldTarget.hidden = !voices.length
    this.onlineNoteTarget.hidden = !voice || voice.localService
    if (voice) this.noticeTarget.hidden = true

    this.rateTarget.textContent = `${this.rate.toLocaleString(document.documentElement.lang)}×`
    this.slowerTarget.disabled = this.rate === RATES[0]
    this.fasterTarget.disabled = this.rate === RATES.at(-1)
  }

  // Cannot read: says why in the options, where another voice can be chosen.
  refuse(voice) {
    this.pause()
    this.showOptions()
    const reason = voice ? (voice.localService ? "failed" : "unreachable") : voicesFor(this.language).length ? "onlineOnly" : "none"
    const language = new Intl.DisplayNames(document.documentElement.lang, { type: "language" }).of(languageOf(this.language))
    this.noticeTarget.lastElementChild.textContent = this.labelsValue[reason].replace("{language}", language)
    this.noticeTarget.hidden = false
    this.dispatch("open-panel", { prefix: "reader", detail: { panel: "listen_options" } })
  }
}
