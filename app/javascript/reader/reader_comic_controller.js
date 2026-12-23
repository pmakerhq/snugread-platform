import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "snugread:reader:comic"
const PREFETCH_AHEAD = 2
const PREFETCH_BEHIND = 1
const SWIPE_DISTANCE = 50
const TYPES = { jpg: "image/jpeg", jpeg: "image/jpeg", png: "image/png", webp: "image/webp", gif: "image/gif", avif: "image/avif" }

// Comic reader (CBZ, CBR): pages are plain images served one by one by Books::PagesController.
// Single page (default) or continuous scroll, fit height or width, both remembered in localStorage.
// Announces each page with a `reader:relocate` event carrying a Readium locator (position = page).
export default class extends Controller {
  static targets = [ "stage", "loading", "error", "errorText", "counter", "slider", "announcer", "chrome", "broken",
                     "first", "previous", "next", "last", "modeButton", "fitButton" ]
  static values = { manifestUrl: String, announce: String, alt: String, slider: String, resume: Object, resumePercentage: Number }

  async connect() {
    this.pages = []
    this.current = 1
    this.preloaded = new Map()
    this.settings = this.loadSettings()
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
    this.observers?.forEach(observer => observer.disconnect())
  }

  async load() {
    const response = await fetch(this.manifestUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
    if (!response.ok) {
      const body = await response.json().catch(() => ({}))
      return this.fail(body.message)
    }
    this.pages = (await response.json()).pages
    if (this.pages.length === 0) return this.fail()

    this.sliderTarget.max = this.pages.length
    for (const target of [ this.sliderTarget, this.modeButtonTarget, this.fitButtonTarget ]) target.disabled = false
    this.loadingTarget.hidden = true
    this.current = this.pageFor(this.resumeValue, this.resumePercentageValue)
    this.render()
  }

  // Page to reopen: the saved page, else the book-wide fraction (locator from another reader), else the stored percentage.
  pageFor(locator, percentage) {
    const count = this.pages.length
    const { position, totalProgression } = locator.locations ?? {}
    if (Number.isInteger(position)) return Math.min(Math.max(position, 1), count)
    const fraction = typeof totalProgression === "number" ? totalProgression : percentage
    return Math.min(count, Math.max(1, Math.round(fraction * (count - 1)) + 1))
  }

  // Opens a bookmark of the panel.
  goToLocator({ detail: { locator } }) {
    this.goTo(this.pageFor(locator, 0))
  }

  fail(message) {
    this.loadingTarget.hidden = true
    if (message) this.errorTextTarget.textContent = message
    this.errorTarget.hidden = false
    this.errorTarget.querySelector("a")?.focus()
  }

  // --- settings
  loadSettings() {
    const defaults = { mode: "single", fit: { single: "height", continuous: "width" } }
    try {
      const saved = JSON.parse(localStorage.getItem(STORAGE_KEY))
      return { mode: saved?.mode === "continuous" ? "continuous" : "single", fit: { ...defaults.fit, ...saved?.fit } }
    } catch {
      return defaults
    }
  }

  saveSettings() {
    try { localStorage.setItem(STORAGE_KEY, JSON.stringify(this.settings)) } catch { /* storage unavailable */ }
  }

  get mode() { return this.settings.mode }
  get fit() { return this.settings.fit[this.mode] }
  get continuous() { return this.mode === "continuous" }

  toggleMode() {
    this.settings.mode = this.continuous ? "single" : "continuous"
    this.saveSettings()
    this.render()
  }

  toggleFit() {
    this.settings.fit[this.mode] = this.fit === "width" ? "height" : "width"
    this.saveSettings()
    this.render()
  }

  // --- rendering
  render() {
    this.observers?.forEach(observer => observer.disconnect())
    this.observers = []
    this.element.dataset.mode = this.mode
    this.element.dataset.fit = this.fit
    this.modeButtonTarget.setAttribute("aria-pressed", this.continuous)
    this.fitButtonTarget.setAttribute("aria-pressed", this.fit === "width")
    this.stageTarget.scrollTo(0, 0)
    if (this.continuous) this.renderContinuous()
    else this.renderSingle()
    this.stageTarget.focus({ preventScroll: true })
  }

  renderSingle() {
    this.stageTarget.replaceChildren(this.buildPage(this.page(this.current), { eager: true }))
    this.relocated()
    this.prefetch()
  }

  renderContinuous() {
    const loader = new IntersectionObserver(entries => {
      for (const entry of entries.filter(e => e.isIntersecting)) {
        loader.unobserve(entry.target)
        const img = entry.target.querySelector("img")
        img.src = img.dataset.src
      }
    }, { root: this.stageTarget, rootMargin: "150% 0px" })
    // The page crossing the middle line of the viewport is the current one.
    const tracker = new IntersectionObserver(entries => {
      const hit = entries.filter(e => e.isIntersecting).at(-1)
      if (hit) {
        this.current = Number(hit.target.dataset.number)
        this.relocated()
      }
    }, { root: this.stageTarget, rootMargin: "-50% 0px -50% 0px" })
    this.observers.push(loader, tracker)

    const figures = this.pages.map(page => this.buildPage(page, { eager: false }))
    this.stageTarget.replaceChildren(...figures)
    figures[this.current - 1].scrollIntoView({ block: "start" })
    figures.forEach(figure => { loader.observe(figure); tracker.observe(figure) })
    this.relocated()
  }

  buildPage(page, { eager }) {
    const figure = document.createElement("figure")
    figure.className = "sr-comic__page"
    figure.dataset.number = page.number
    figure.dataset.state = "loading"
    this.sizeFigure(figure, page.width, page.height)

    const img = document.createElement("img")
    img.className = "sr-comic__img"
    img.alt = this.altValue.replace("{page}", page.number).replace("{count}", this.pages.length)
    img.decoding = "async"
    img.addEventListener("load", () => {
      figure.dataset.state = "loaded"
      this.sizeFigure(figure, img.naturalWidth, img.naturalHeight)
    })
    img.addEventListener("error", () => this.broken(figure, img, page))
    if (eager) {
      img.src = page.url
    } else {
      img.loading = "lazy"
      img.dataset.src = page.url
    }
    figure.append(img)
    return figure
  }

  sizeFigure(figure, width, height) {
    if (!width || !height) return
    figure.style.setProperty("--ar", `${width} / ${height}`)
    figure.toggleAttribute("data-landscape", width > height)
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

  goTo(number) {
    const target = Math.min(Math.max(Math.round(number), 1), this.pages.length)
    if (this.continuous) {
      this.current = target
      this.stageTarget.children[target - 1].scrollIntoView({ block: "start" })
      this.relocated()
    } else if (target !== this.current) {
      this.current = target
      this.renderSingle()
      this.stageTarget.scrollTo(0, 0)
    }
  }

  first() { this.goTo(1) }
  previous() { this.goTo(this.current - 1) }
  next() { this.goTo(this.current + 1) }
  last() { this.goTo(this.pages.length) }
  preview() { this.updateCounter(Number(this.sliderTarget.value)) }
  jump() { this.goTo(Number(this.sliderTarget.value)) }

  prefetch() {
    const wanted = []
    for (let n = this.current - PREFETCH_BEHIND; n <= this.current + PREFETCH_AHEAD; n++) {
      if (n >= 1 && n <= this.pages.length && n !== this.current) wanted.push(n)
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
  updateCounter(page) {
    this.counterTarget.textContent = `${page} / ${this.pages.length}`
    this.sliderTarget.setAttribute("aria-valuetext", this.sliderValue.replace("{page}", page).replace("{count}", this.pages.length))
  }

  relocated() {
    const page = this.current
    const count = this.pages.length
    this.sliderTarget.value = page
    this.updateCounter(page)
    this.firstTarget.disabled = this.previousTarget.disabled = page <= 1
    this.nextTarget.disabled = this.lastTarget.disabled = page >= count
    this.announcerTarget.textContent = this.announceValue.replace("{page}", page).replace("{count}", count)

    const entry = this.page(page)
    const locator = {
      href: entry.name,
      type: TYPES[entry.name.split(".").pop().toLowerCase()],
      locations: { progression: 0, totalProgression: count > 1 ? (page - 1) / (count - 1) : 0, position: page }
    }
    this.dispatch("relocate", { prefix: "reader", detail: { locator } })
    if (!this.continuous) this.prefetch()
  }

  // --- input
  tap(event) {
    if (event.target.closest("button, a")) return

    const { left, width } = this.stageTarget.getBoundingClientRect()
    const third = (event.clientX - left) / width
    if (third < 1 / 3 && !this.continuous) this.previous()
    else if (third > 2 / 3 && !this.continuous) this.next()
    else if (third >= 1 / 3 && third <= 2 / 3) this.toggleChrome()
  }

  toggleChrome() {
    const hide = !this.chromeTargets[0].hidden
    this.chromeTargets.forEach(element => { element.hidden = hide })
  }

  swipeStart(event) { this.swipe = { x: event.changedTouches[0].clientX, y: event.changedTouches[0].clientY } }

  swipeEnd(event) {
    if (!this.swipe || this.continuous) return
    const dx = event.changedTouches[0].clientX - this.swipe.x
    const dy = event.changedTouches[0].clientY - this.swipe.y
    this.swipe = null
    if (Math.abs(dx) < SWIPE_DISTANCE || Math.abs(dx) < Math.abs(dy) * 2) return
    if (dx < 0) this.next()
    else this.previous()
  }

  keydown(event) {
    if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return
    if (!this.pages.length || this.element.querySelector("dialog[open]")) return
    if (event.target.closest?.("input, select, textarea")) return

    const down = event.key === "PageDown" || (event.key === " " && !event.shiftKey)
    const up = event.key === "PageUp" || (event.key === " " && event.shiftKey)
    if ((down || up) && this.continuous) return // native scrolling

    const actions = {
      ArrowLeft: () => this.previous(),
      ArrowRight: () => this.next(),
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
