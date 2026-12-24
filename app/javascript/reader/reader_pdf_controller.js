import { Controller } from "@hotwired/stimulus"
import { getDocument, GlobalWorkerOptions } from "pdfjs-dist/build/pdf.mjs"
import { EventBus, LinkTarget, PDFLinkService, PDFViewer, RenderingStates, ScrollMode } from "pdfjs-dist/web/pdf_viewer.mjs"

// Scrolling a result into view may still change the page the viewer calls current.
const SETTLE = 300

// Thin PDF viewer on pdfjs-dist (docs/decisions/0001-web-reader.md): canvas plus text layer, pages rendered
// lazily, bytes streamed with Range requests. Announces each page with a `reader:relocate` event carrying
// a Readium locator (position = page, fragments = ["page=N"]).
export default class extends Controller {
  static targets = [ "container", "viewer", "loading", "loadingPercent", "error", "errorTitle", "errorText", "announcer",
                     "first", "previous", "next", "last", "pageInput", "count", "zoom", "zoomIn", "zoomOut", "single" ]
  static values = { fileUrl: String, workerUrl: String, announce: String, resume: Object, resumePercentage: Number }

  async connect() {
    this.keydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.keydown)
    this.containerTarget.focus()
    try {
      await this.open()
    } catch (error) {
      console.error(error)
      this.fail(error)
    }
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    this.resizeObserver?.disconnect()
    this.loadingTask?.destroy()
  }

  async open() {
    GlobalWorkerOptions.workerSrc = this.workerUrlValue

    const eventBus = new EventBus()
    const linkService = new PDFLinkService({ eventBus, externalLinkTarget: LinkTarget.BLANK, externalLinkRel: "noopener noreferrer" })
    this.linkService = linkService
    this.viewer = new PDFViewer({ container: this.containerTarget, viewer: this.viewerTarget, eventBus, linkService, textLayerMode: 1, annotationMode: 1 })
    linkService.setViewer(this.viewer)

    eventBus.on("pagesinit", () => this.ready())
    eventBus.on("pagechanging", ({ pageNumber }) => this.relocated(pageNumber))
    eventBus.on("scalechanging", ({ scale, presetValue }) => this.scaled(scale, presetValue))

    this.loadingTask = getDocument({
      url: this.fileUrlValue,
      isEvalSupported: false,
      enableScripting: false,
      cMapUrl: "/pdfjs/cmaps/",
      standardFontDataUrl: "/pdfjs/standard_fonts/",
      wasmUrl: "/pdfjs/wasm/"
    })
    this.loadingTask.onProgress = ({ loaded, total }) => {
      if (total) this.loadingPercentTarget.textContent = `${Math.min(100, Math.round(loaded / total * 100))}%`
    }
    const pdf = await this.loadingTask.promise
    this.viewer.setDocument(pdf)
    linkService.setDocument(pdf, null)
    this.publishToc(pdf)
    this.dispatch("open", { prefix: "reader", detail: { pdf } })
  }

  ready() {
    this.defaultScale = matchMedia("(max-width: 639px)").matches ? "page-width" : "page-fit"
    this.viewer.currentScaleValue = this.defaultScale
    this.countTarget.textContent = this.viewer.pagesCount
    this.pageInputTarget.max = this.viewer.pagesCount
    for (const target of [ this.zoomTarget, this.zoomInTarget, this.zoomOutTarget, this.singleTarget ]) target.disabled = false
    this.loadingTarget.hidden = true
    this.containerTarget.focus()
    this.viewer.currentPageNumber = this.resumePage()
    this.relocated(this.viewer.currentPageNumber)
    // Preset zoom modes follow the container (resize, orientation change) and stay on the current page.
    this.resizeObserver = new ResizeObserver(() => {
      if (this.preset) this.viewer.currentScaleValue = this.preset
    })
    this.resizeObserver.observe(this.containerTarget)
  }

  // Page to reopen: the saved page, else the book-wide fraction (locator from another reader), else the stored percentage.
  resumePage() {
    return this.pageFor(this.resumeValue, this.resumePercentageValue)
  }

  // Opens a bookmark of the panel.
  goToLocator({ detail: { locator } }) {
    this.viewer.currentPageNumber = this.pageFor(locator, 0)
  }

  // Shows a search result without taking its page for the reading position, which is held until the reader goes to
  // another page. target: { page, show }, show being called with the text layer once the page is drawn.
  async peek({ detail: { target: { page, show } } }) {
    this.held = "going"
    this.viewer.currentPageNumber = page
    show(await this.textLayer(page))
    await new Promise(resolve => setTimeout(resolve, SETTLE))
    this.held = "there"
  }

  textLayer(page) {
    const { eventBus } = this.viewer
    const { textLayer, renderingState } = this.viewer.getPageView(page - 1)
    if (textLayer?.div.childElementCount && renderingState === RenderingStates.FINISHED) return textLayer.div
    return new Promise(resolve => {
      const rendered = ({ pageNumber, source }) => {
        if (pageNumber !== page) return
        eventBus.off("textlayerrendered", rendered)
        resolve(source.textLayer.div)
      }
      eventBus.on("textlayerrendered", rendered)
    })
  }

  pageFor(locator, percentage) {
    const count = this.viewer.pagesCount
    const { position, totalProgression } = locator.locations ?? {}
    if (Number.isInteger(position)) return Math.min(Math.max(position, 1), count)
    const fraction = typeof totalProgression === "number" ? totalProgression : percentage
    return Math.min(count, Math.max(1, Math.round(fraction * (count - 1)) + 1))
  }

  // --- navigation
  first() { this.viewer.currentPageNumber = 1 }
  previous() { this.viewer.previousPage() }
  next() { this.viewer.nextPage() }
  last() { this.viewer.currentPageNumber = this.viewer.pagesCount }

  jump() {
    const page = Number.parseInt(this.pageInputTarget.value, 10)
    if (Number.isNaN(page)) {
      this.pageInputTarget.value = this.viewer.currentPageNumber
    } else {
      this.viewer.currentPageNumber = Math.min(Math.max(page, 1), this.viewer.pagesCount)
      this.pageInputTarget.value = this.viewer.currentPageNumber
    }
  }

  selectInput() { this.pageInputTarget.select() }

  goTo({ detail: { href } }) {
    const dest = this.dests?.get(href)
    if (dest) this.linkService.goToDestination(dest)
  }

  // --- zoom
  get steps() { return this.zoomTarget.options && [ ...this.zoomTarget.options ].map(o => Number(o.value)).filter(Boolean) }

  zoomIn() { this.viewer.currentScaleValue = String(this.steps.find(s => s > this.viewer.currentScale + 0.005) ?? this.steps.at(-1)) }
  zoomOut() { this.viewer.currentScaleValue = String(this.steps.findLast(s => s < this.viewer.currentScale - 0.005) ?? this.steps[0]) }
  setZoom() { this.viewer.currentScaleValue = this.zoomTarget.value }
  resetZoom() { this.viewer.currentScaleValue = this.defaultScale }

  toggleSingle() {
    const single = this.singleTarget.getAttribute("aria-pressed") !== "true"
    this.singleTarget.setAttribute("aria-pressed", single)
    this.viewer.scrollMode = single ? ScrollMode.PAGE : ScrollMode.VERTICAL
    this.viewer.currentPageNumber = this.viewer.currentPageNumber
  }

  scaled(scale, presetValue) {
    this.preset = presetValue === "page-fit" || presetValue === "page-width" ? presetValue : null
    const option = this.preset ? [ ...this.zoomTarget.options ].find(o => o.value === this.preset)
      : [ ...this.zoomTarget.options ].find(o => Math.abs(Number(o.value) - scale) < 0.005)
    if (option) this.zoomTarget.value = option.value
  }

  // --- state
  relocated(page) {
    if (this.held === "there") this.held = null
    const count = this.viewer.pagesCount
    this.pageInputTarget.value = page
    this.firstTarget.disabled = this.previousTarget.disabled = page <= 1
    this.nextTarget.disabled = this.lastTarget.disabled = page >= count
    this.announcerTarget.textContent = this.announceValue.replace("{page}", page).replace("{count}", count)

    const locator = {
      href: "publication.pdf",
      type: "application/pdf",
      locations: {
        progression: 0,
        totalProgression: count > 1 ? (page - 1) / (count - 1) : 0,
        position: page,
        fragments: [ `page=${page}` ]
      }
    }
    this.dispatch("relocate", { prefix: "reader", detail: { locator, held: Boolean(this.held) } })
  }

  async publishToc(pdf) {
    const outline = await pdf.getOutline().catch(() => null)
    this.dests = new Map()
    const convert = entries => entries.map(entry => {
      const id = `outline-${this.dests.size}`
      if (entry.dest) this.dests.set(id, entry.dest)
      return { id, href: id, label: entry.title, subitems: convert(entry.items ?? []) }
    })
    if (outline?.length) this.dispatch("toc", { prefix: "reader", detail: { toc: convert(outline) } })
  }

  keydown(event) {
    if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return
    if (!this.viewer?.pagesCount || this.element.querySelector("dialog[open]")) return
    if (event.target.closest?.("input, select, textarea")) return

    const actions = {
      ArrowLeft: () => this.previous(),
      PageUp: () => this.previous(),
      ArrowRight: () => this.next(),
      PageDown: () => this.next(),
      b: () => this.dispatch("toggle-bookmark", { prefix: "reader" }),
      Home: () => this.first(),
      End: () => this.last(),
      "+": () => this.zoomIn(),
      "=": () => this.zoomIn(),
      "-": () => this.zoomOut(),
      "0": () => this.resetZoom()
    }
    const action = actions[event.key]
    if (!action) return
    event.preventDefault()
    action()
  }

  fail(error) {
    this.loadingTarget.hidden = true
    if (error?.name === "PasswordException") {
      this.errorTitleTarget.textContent = this.errorTitleTarget.dataset.password
      this.errorTextTarget.textContent = this.errorTextTarget.dataset.password
    } else if (error?.status === 404) {
      this.errorTextTarget.textContent = this.errorTextTarget.dataset.notFound
    }
    this.errorTarget.hidden = false
    this.errorTarget.querySelector("a")?.focus()
  }
}
