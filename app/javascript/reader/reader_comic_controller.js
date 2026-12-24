import { Controller } from "@hotwired/stimulus"
import { patch } from "@rails/request.js"
import { isWide, spreads } from "./comic_spreads"

const STORAGE_KEY = "snugread:reader:comic"
const PREFETCH_AHEAD = 2
const PREFETCH_BEHIND = 1
const SWIPE_DISTANCE = 50
const SCROLL_IDLE = 250 // ms without scrolling before the place inside a page is announced
const TYPES = { jpg: "image/jpeg", jpeg: "image/jpeg", png: "image/png", webp: "image/webp", gif: "image/gif", avif: "image/avif" }

// Comic reader (CBZ, CBR): pages are plain images served one by one by Books::PagesController.
// One page, two facing pages or one continuous strip, from left to right or right to left: remembered on the server per
// user and series (ComicSetting). The fit depends on the screen, so it stays in localStorage.
// `this.current` is the page of the locator and `this.progression` how far down it (only a strip moves it): changing the
// layout never touches them, so the reader stays where they were.
// Announces each page with a `reader:relocate` event carrying a Readium locator (position = page).
export default class extends Controller {
  static targets = [ "stage", "loading", "error", "errorText", "counter", "slider", "announcer", "chrome", "controls", "broken",
                     "first", "previous", "next", "last", "layoutButton", "choice", "fitGroup", "upright", "shiftGroup", "shift", "unsaved" ]
  static values = { manifestUrl: String, settingsUrl: String, announce: String, announcePair: String, alt: String, upright: String,
                    resume: Object, resumePercentage: Number }

  async connect() {
    this.pages = []
    this.current = 1
    this.progression = 0
    this.preloaded = new Map()
    this.fit = this.loadFit()
    this.keydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.keydown)
    try {
      await this.load()
    } catch (error) {
      console.error(error)
      this.fail()
    }
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    this.loader?.disconnect()
    this.resizer?.disconnect()
    clearTimeout(this.idle)
  }

  async load() {
    const response = await fetch(this.manifestUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
    if (!response.ok) {
      const body = await response.json().catch(() => ({}))
      return this.fail(body.message)
    }
    const { pages, settings } = await response.json()
    this.pages = pages
    this.settings = settings
    if (this.pages.length === 0) return this.fail()

    this.sliderTarget.max = this.pages.length
    this.sliderTarget.disabled = this.layoutButtonTarget.disabled = false
    this.loadingTarget.hidden = true
    this.moveTo(this.resumeValue, this.resumePercentageValue)
    this.render()
    this.focusPage()
    this.resizer = new ResizeObserver(() => this.resized())
    this.resizer.observe(this.stageTarget)
  }

  // Page to reopen: the saved page, else the book-wide fraction (locator from another reader), else the stored percentage.
  pageFor(locator, percentage) {
    const count = this.pages.length
    const { position, totalProgression } = locator.locations ?? {}
    if (Number.isInteger(position)) return Math.min(Math.max(position, 1), count)
    const fraction = typeof totalProgression === "number" ? totalProgression : percentage
    return Math.min(count, Math.max(1, Math.round(fraction * (count - 1)) + 1))
  }

  moveTo(locator, percentage) {
    const { position, progression } = locator.locations ?? {}
    this.current = this.pageFor(locator, percentage)
    this.progression = position === this.current && progression > 0 && progression < 1 ? progression : 0
  }

  // Opens a bookmark of the panel.
  goToLocator({ detail: { locator } }) {
    this.moveTo(locator, 0)
    this.show()
  }

  fail(message) {
    this.loadingTarget.hidden = true
    if (message) this.errorTextTarget.textContent = message
    this.errorTarget.hidden = false
    this.errorTarget.querySelector("a")?.focus()
  }

  // --- settings
  loadFit() {
    try {
      const { fit } = JSON.parse(localStorage.getItem(STORAGE_KEY)) ?? {}
      return (fit?.single ?? fit) === "width" ? "width" : "height" // an object before the page layout panel
    } catch {
      return "height"
    }
  }

  get scrolling() { return this.settings.layout === "scroll" }
  // Two pages only fit a screen wider than it is tall.
  get paired() { return this.settings.layout === "double" && this.stageTarget.clientWidth > this.stageTarget.clientHeight }
  get rtl() { return this.settings.direction === "rtl" }

  choose({ target: { name, value } }) {
    if (name === "fit") {
      this.fit = value
      try { localStorage.setItem(STORAGE_KEY, JSON.stringify({ fit: value })) } catch { /* storage unavailable */ }
    } else {
      this.settings[name] = value
      this.save({ [name]: value })
    }
    this.render()
  }

  // One request at a time, so the last choice is the one kept. A failed save keeps the choice on this page.
  save(settings) {
    this.saving = Promise.resolve(this.saving).then(async () => {
      const response = await patch(this.settingsUrlValue, { body: JSON.stringify({ comic_settings: settings }), contentType: "application/json", responseKind: "json" }).catch(() => null)
      this.unsavedTarget.hidden = Boolean(response?.ok)
    })
  }

  // First page whose place in a pair can change: a cover or a wide page is always alone, so the one after it.
  get shiftable() {
    const page = this.page(this.visible[0])
    return page.number === 1 || isWide(page) ? page.number + 1 : page.number
  }

  // The page made to stand alone that shifts the pairs shown now, if any.
  // ponytail: one shift between two wide pages can be undone from here, which fits a scan with one bad cut per chapter.
  get shiftedAt() {
    const standalone = this.settings.standalone_pages
    for (let n = Math.max(this.shiftable, this.visible.at(-1)); n > 1 && this.page(n) && !isWide(this.page(n)); n--) if (standalone.includes(n)) return n
  }

  toggleShift() {
    const standalone = this.settings.standalone_pages
    const shiftedAt = this.shiftedAt
    this.settings.standalone_pages = shiftedAt ? standalone.filter(n => n !== shiftedAt) : [ ...standalone, this.shiftable ]
    this.save({ standalone_pages: this.settings.standalone_pages })
    this.render()
  }

  syncPanel() {
    const chosen = { ...this.settings, fit: this.fit }
    this.choiceTargets.forEach(input => { input.checked = chosen[input.name] === input.value })
    this.fitGroupTarget.disabled = this.scrolling
    this.uprightTarget.textContent = this.settings.layout === "double" && !this.paired ? this.uprightValue : ""
    this.shiftGroupTarget.hidden = !this.showsPairs
    if (this.showsPairs) this.syncShift()
  }

  syncShift() {
    const shifted = Boolean(this.shiftedAt)
    const state = this.shiftTarget.querySelector(".sr-toggle__state")
    this.shiftTarget.disabled = !this.page(this.shiftable) || isWide(this.page(this.shiftable))
    this.shiftTarget.setAttribute("aria-checked", shifted)
    state.textContent = shifted ? state.dataset.on : state.dataset.off
  }

  focusPage() { this.stageTarget.focus({ preventScroll: true }) }

  // --- rendering
  render() {
    this.loader?.disconnect()
    this.showsPairs = this.paired
    this.spreads = this.showsPairs ? spreads(this.pages, this.settings.standalone_pages) : this.pages.map(page => [ page.number ])
    this.element.dataset.mode = this.scrolling ? "scroll" : this.showsPairs ? "double" : "single"
    this.element.dataset.fit = this.fit
    // The slider and the order of the buttons follow the direction of the pages natively.
    this.controlsTarget.dir = this.settings.direction
    if (this.scrolling) this.renderStrip()
    else this.renderSpread()
    this.syncPanel()
  }

  get visible() { return this.spreads.find(spread => spread.includes(this.current)) }

  renderSpread() {
    const spread = document.createElement("div")
    spread.className = "sr-comic__spread"
    spread.dir = this.settings.direction // the pages stay in reading order in the document
    spread.append(...this.visible.map(number => this.buildPage(this.page(number), { eager: true })))
    this.stageTarget.replaceChildren(spread)
    this.sizeSpread()
    this.stageTarget.scrollTo(0, 0)
    this.relocated()
  }

  // Every page has its box, only the ones near the screen hold their image: a chapter of several hundred
  // images never sits in memory at once.
  renderStrip() {
    const loader = this.loader = new IntersectionObserver(entries => {
      for (const { target, isIntersecting } of entries) {
        if (isIntersecting) this.loadPage(target)
        else this.unloadPage(target)
      }
    }, { root: this.stageTarget, rootMargin: "200% 0px" })
    const figures = this.pages.map(page => this.buildPage(page, { eager: false }))
    this.stageTarget.replaceChildren(...figures)
    this.place()
    figures.forEach(figure => loader.observe(figure))
    this.relocated()
  }

  loadPage(figure) {
    const img = figure.querySelector("img")
    if (img.hasAttribute("src")) return
    figure.dataset.state = "loading"
    img.src = this.page(Number(figure.dataset.number)).url
  }

  unloadPage(figure) {
    figure.querySelector("img").removeAttribute("src")
    figure.querySelector(".sr-comic__broken")?.remove()
    figure.dataset.state = "idle"
  }

  // Scrolls the strip to the current place: the top of the page, or the point that was in the middle of the screen.
  place() {
    const stage = this.stageTarget
    const figure = stage.children[this.current - 1]
    stage.scrollTop = this.progression ? figure.offsetTop + this.progression * figure.offsetHeight - stage.clientHeight / 2 : figure.offsetTop
    this.placedAt = stage.scrollTop
  }

  // The page crossing the middle of the screen is the current one. The scroll event of place() itself is not a move:
  // a page shorter than half the screen stays the current one until the reader scrolls.
  scrolled() {
    const stage = this.stageTarget
    if (!this.scrolling || Math.abs(stage.scrollTop - this.placedAt) < 2) return

    this.placedAt = NaN
    const count = this.pages.length
    const middle = stage.scrollTop + stage.clientHeight / 2
    let page = this.current
    while (page < count && stage.children[page].offsetTop <= middle) page++
    while (page > 1 && stage.children[page - 1].offsetTop > middle) page--
    const figure = stage.children[page - 1]
    this.progression = Math.min(.9999, Math.max(.0001, Number(((middle - figure.offsetTop) / figure.offsetHeight).toFixed(4))))
    // A last page too short to reach the middle is still read.
    if (stage.scrollTop + stage.clientHeight >= stage.scrollHeight - 2 && page !== count) {
      page = count
      this.progression = 0
    }
    clearTimeout(this.idle)
    if (page === this.current) {
      this.idle = setTimeout(() => this.relocated(), SCROLL_IDLE)
    } else {
      this.current = page
      this.relocated()
    }
  }

  // Turning the device or resizing the window changes the height of every page above.
  resized() {
    if (this.paired !== this.showsPairs) this.render()
    else if (this.scrolling) this.place()
  }

  buildPage(page, { eager }) {
    const figure = document.createElement("figure")
    figure.className = "sr-comic__page"
    figure.dataset.number = page.number
    figure.dataset.state = "loading"
    this.sizeFigure(figure, page)

    const img = document.createElement("img")
    img.className = "sr-comic__img"
    img.alt = this.altValue.replace("{page}", page.number).replace("{count}", this.pages.length)
    img.decoding = "async"
    img.addEventListener("load", () => {
      figure.dataset.state = "loaded"
      if (!page.width) this.measured(figure, page, img)
    })
    img.addEventListener("error", () => this.broken(figure, img, page))
    if (eager) img.src = page.url
    else figure.dataset.state = "idle"
    figure.append(img)
    return figure
  }

  sizeFigure(figure, { width, height }) {
    if (width && height) figure.style.setProperty("--ar", width / height)
  }

  sizeSpread() {
    const spread = this.stageTarget.firstElementChild
    const ratios = [ ...spread.children ].map(figure => Number(figure.style.getPropertyValue("--ar")) || 2 / 3)
    spread.style.setProperty("--ar", ratios.reduce((sum, ratio) => sum + ratio, 0))
  }

  // The server could not read the size of this page: known now, it may push the strip down or turn out to be wide.
  measured(figure, page, img) {
    page.width = img.naturalWidth
    page.height = img.naturalHeight
    if (this.showsPairs && isWide(page)) return this.render()

    this.sizeFigure(figure, page)
    if (this.scrolling) this.place()
    else this.sizeSpread()
  }

  broken(figure, img, page) {
    figure.dataset.state = "error"
    figure.querySelector(".sr-comic__broken")?.remove()
    const placeholder = this.brokenTarget.content.firstElementChild.cloneNode(true)
    placeholder.querySelector("[data-broken-text]").textContent = placeholder.querySelector("[data-broken-text]").textContent.replace("{page}", page.number)
    figure.append(placeholder)
  }

  retry({ currentTarget }) {
    const figure = currentTarget.closest(".sr-comic__page")
    const img = figure.querySelector("img")
    figure.querySelector(".sr-comic__broken").remove()
    figure.dataset.state = "loading"
    const src = this.page(Number(figure.dataset.number)).url
    img.removeAttribute("src")
    img.src = src
  }

  // --- navigation
  page(number) { return this.pages[number - 1] }

  get spreadIndex() { return this.spreads.indexOf(this.visible) }

  goTo(number) {
    this.current = Math.min(Math.max(Math.round(number), 1), this.pages.length)
    this.progression = 0
    this.show()
  }

  // Shows the current place.
  show() {
    if (this.scrolling) {
      this.place()
      this.relocated()
    } else if (this.stageTarget.querySelector(".sr-comic__page").dataset.number === String(this.visible[0])) {
      this.relocated()
    } else {
      this.renderSpread()
    }
  }

  turn(step) {
    const spread = this.spreads[this.spreadIndex + step]
    if (spread) this.goTo(spread[0])
  }

  first() { this.goTo(1) }
  previous() { this.turn(-1) }
  next() { this.turn(1) }
  last() { this.goTo(this.pages.length) }
  preview() { this.updateCounter(this.spreads.find(spread => spread.includes(Number(this.sliderTarget.value)))) }
  jump() { this.goTo(Number(this.sliderTarget.value)) }

  prefetch() {
    const visible = this.visible
    const wanted = []
    for (let n = visible[0] - PREFETCH_BEHIND; n <= visible.at(-1) + PREFETCH_AHEAD; n++) {
      if (n >= 1 && n <= this.pages.length && !visible.includes(n)) wanted.push(n)
    }
    for (const n of wanted) {
      if (this.preloaded.has(n)) continue
      const img = new Image()
      img.src = this.page(n).url
      this.preloaded.set(n, img)
    }
    // Keep the window small: forget what is far behind.
    for (const n of this.preloaded.keys()) if (!wanted.includes(n)) this.preloaded.delete(n)
  }

  // --- state
  updateCounter(pages) {
    this.counterTarget.textContent = `${pages.join("–")} / ${this.pages.length}`
    this.sliderTarget.setAttribute("aria-valuetext", this.describe(pages))
  }

  describe(pages) {
    const text = pages.length > 1 ? this.announcePairValue.replace("{first}", pages[0]).replace("{last}", pages[1]) : this.announceValue.replace("{page}", pages[0])
    return text.replace("{count}", this.pages.length)
  }

  relocated() {
    clearTimeout(this.idle)
    const page = this.current
    const count = this.pages.length
    const visible = this.visible
    this.sliderTarget.value = page
    this.updateCounter(visible)
    this.firstTarget.disabled = this.previousTarget.disabled = visible[0] === 1
    this.nextTarget.disabled = this.lastTarget.disabled = visible.at(-1) === count
    const description = this.describe(visible)
    if (this.announcerTarget.textContent !== description) this.announcerTarget.textContent = description
    if (this.showsPairs) this.syncShift()

    const entry = this.page(page)
    const locator = {
      href: entry.name,
      type: TYPES[entry.name.split(".").pop().toLowerCase()],
      // The last pair of pages finishes the book, wherever the locator points inside it.
      locations: { progression: this.progression, totalProgression: count > 1 ? (visible.at(-1) - 1) / (count - 1) : 0, position: page }
    }
    this.dispatch("relocate", { prefix: "reader", detail: { locator, positions: visible } })
    if (!this.scrolling) this.prefetch()
  }

  // --- input
  tap(event) {
    if (event.target.closest("button, a")) return

    const { left, width } = this.stageTarget.getBoundingClientRect()
    const third = (event.clientX - left) / width
    if (third >= 1 / 3 && third <= 2 / 3) this.toggleChrome()
    else if (!this.scrolling) this.turnTowards(third > 2 / 3 ? "right" : "left")
  }

  // The next page is on the right, or on the left when the comic reads from right to left.
  turnTowards(side) {
    if ((side === "right") !== this.rtl) this.next()
    else this.previous()
  }

  toggleChrome() {
    const hide = !this.chromeTargets[0].hidden
    this.chromeTargets.forEach(element => { element.hidden = hide })
  }

  swipeStart(event) { this.swipe = { x: event.changedTouches[0].clientX, y: event.changedTouches[0].clientY } }

  swipeEnd(event) {
    if (!this.swipe || this.scrolling) return
    const dx = event.changedTouches[0].clientX - this.swipe.x
    const dy = event.changedTouches[0].clientY - this.swipe.y
    this.swipe = null
    if (Math.abs(dx) < SWIPE_DISTANCE || Math.abs(dx) < Math.abs(dy) * 2) return
    this.turnTowards(dx < 0 ? "right" : "left")
  }

  keydown(event) {
    if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return
    if (!this.pages.length || this.element.querySelector("dialog[open]")) return
    if (event.target.closest?.("input, select, textarea")) return
    if (event.key === " " && event.target.closest?.("button, a")) return // Space presses the focused button

    const down = event.key === "PageDown" || (event.key === " " && !event.shiftKey)
    const up = event.key === "PageUp" || (event.key === " " && event.shiftKey)
    if ((down || up) && this.scrolling) return // native scrolling

    const actions = {
      ArrowLeft: () => this.turnTowards("left"),
      ArrowRight: () => this.turnTowards("right"),
      b: () => this.dispatch("toggle-bookmark", { prefix: "reader" }),
      Home: () => this.first(),
      End: () => this.last()
    }
    let action = actions[event.key]
    if (down) action = () => this.canScroll(1) ? this.scrollPage(1) : this.next()
    if (up) action = () => this.canScroll(-1) ? this.scrollPage(-1) : this.previous()
    if (!action) return
    event.preventDefault()
    action()
  }

  // A tall page (fit width) scrolls before the next page turns.
  canScroll(direction) {
    const stage = this.stageTarget
    return direction > 0 ? stage.scrollTop + stage.clientHeight < stage.scrollHeight - 1 : stage.scrollTop > 0
  }

  scrollPage(direction) { this.stageTarget.scrollBy(0, direction * this.stageTarget.clientHeight * 0.9) }
}
