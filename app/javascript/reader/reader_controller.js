import { Controller } from "@hotwired/stimulus"
import { sameText, search } from "./text_quote"
import "foliate-js/view.js"
import { sectionIndex } from "./section_index"

const MARGINS = { narrow: { gap: "3%", inlineSize: "960px" }, normal: { gap: "6%", inlineSize: "720px" }, wide: { gap: "12%", inlineSize: "560px" } }
// Whitelisted stacks: nothing user-supplied reaches the book's CSS.
const FONTS = {
  serif: 'Georgia, "Iowan Old Style", "Times New Roman", serif',
  sans_serif: 'system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", sans-serif',
  dyslexic: '"OpenDyslexic", "Atkinson Hyperlegible Next", sans-serif'
}
const BASE_FONT_SIZE = 20

const measurable = anchor => {
  const element = anchor?.startContainer?.nodeType === Node.ELEMENT_NODE && anchor.startContainer
  return element && !anchor.getClientRects().length ? element : anchor
}

// Mounts foliate-js on the book file, wires keyboard, touch and edge buttons, and announces each
// position with a `reader:relocate` event carrying a Readium locator (docs/decisions/0001-web-reader.md).
export default class extends Controller {
  static targets = [ "stage", "left", "right", "loading", "loadingPercent", "error", "errorText", "chapter", "footer", "footChapter", "percent", "bar", "fill", "announcer" ]
  static values = { fileUrl: String, announce: String, noToc: String, resume: Object, resumePercentage: Number, settings: Object, dyslexicUrl: String }

  async connect() {
    this.keydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.keydown)
    // Theme "system" follows the OS live: the page colors flip with the media query, the book restyles here.
    this.systemTheme = matchMedia("(prefers-color-scheme: dark)")
    this.restyle = () => this.view && this.applySettings()
    this.systemTheme.addEventListener("change", this.restyle)
    this.stageTarget.focus()
    try {
      const file = await this.download()
      await this.open(file)
    } catch (error) {
      console.error(error)
      this.fail(error)
    }
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    this.systemTheme.removeEventListener("change", this.restyle)
    this.view?.close()
  }

  goLeft() { this.view?.goLeft() }
  goRight() { this.view?.goRight() }

  goTo({ detail: { href } }) {
    this.view?.goTo(href)
  }

  // Shows a place without taking it for the reading position: a search result, a note. It is held until the
  // reader turns a page or goes somewhere else. target: { index, anchor }, as foliate-js resolves them, or a locator.
  async peek({ detail: { target, locator } }) {
    this.held = "going"
    target ??= this.view.resolveNavigation(await this.locatorTarget(this.view, locator, 0) ?? { fraction: 0 })
    try {
      // The words of a note tell its place: a native client sends no CFI, and the file may have changed.
      const words = locator && await this.quoteTarget(this.view, locator)
      await this.view.renderer.goTo(words ? this.view.resolveNavigation(words) : target)
    } finally {
      this.held = "there"
    }
  }

  // Fetches the whole file (foliate-js reads it as a Blob), reporting progress when the size is known.
  async download() {
    const response = await fetch(this.fileUrlValue, { credentials: "same-origin" })
    if (!response.ok) throw Object.assign(new Error(`${response.status} ${response.statusText}`), { status: response.status })

    const total = Number(response.headers.get("Content-Length")) || 0
    const chunks = []
    let received = 0
    const reader = response.body.getReader()
    for (;;) {
      const { done, value } = await reader.read()
      if (done) break
      chunks.push(value)
      received += value.length
      if (total) this.loadingPercentTarget.textContent = `${Math.min(100, Math.round(received / total * 100))}%`
    }
    return new File(chunks, "book", { type: response.headers.get("Content-Type") || "" })
  }

  async open(file) {
    const view = document.createElement("foliate-view")
    view.className = "block h-full w-full"
    this.view = view
    this.stageTarget.append(view)
    await view.open(file)
    this.dispatch("open", { detail: { view, styles: () => this.bookStyles() } })

    const { renderer } = view
    // foliate-js race (paginator.js, pinned SHA and upstream HEAD alike): the paginator re-renders on every
    // resize, its first one included, even while a section's iframe is still loading, and columnize()
    // throws on that half-parsed document. MOBI sections load fast enough to hit it on open. Skipping the
    // render is safe: the section renders itself with the current size once loaded.
    if (renderer.localName === "foliate-paginator") {
      const render = renderer.render.bind(renderer)
      renderer.render = () => {
        const [content] = renderer.getContents()
        if (!content || content.doc?.body) render()
      }
      // A place on a page without text (a cover) is a range that covers nothing, which the paginator does not go to:
      // the page stays blank. Its element stands in for it.
      const goTo = renderer.goTo.bind(renderer)
      renderer.goTo = async target => {
        const { anchor, ...rest } = await target
        return goTo({ ...rest, anchor: typeof anchor === "function" ? doc => measurable(anchor(doc)) : anchor })
      }
    }
    if (!matchMedia("(prefers-reduced-motion: reduce)").matches) renderer.setAttribute("animated", "")
    renderer.setAttribute("max-column-count", "1")
    this.applySettings()

    view.addEventListener("load", ({ detail: { doc } }) => doc.addEventListener("keydown", this.keydown))
    view.addEventListener("external-link", event => {
      event.preventDefault()
      const { href_ } = event.detail
      if (/^https?:/i.test(href_)) window.open(href_, "_blank", "noopener,noreferrer")
    })
    // Registered after the view's own listener, so view.lastLocation is already up to date.
    renderer.addEventListener("relocate", ({ detail }) => this.relocated(detail))

    this.publishToc(view.book.toc)
    await view.init({ lastLocation: await this.resumeTarget(view), showTextStart: true })
    this.loadingTarget.hidden = true
    this.stageTarget.focus()
    this.dispatch("layout", { detail: { fixed: view.isFixedLayout } })
  }

  // Applies the display settings to the open book: margins re-paginate and styles restyle it, and the
  // engine keeps the reading position (it anchors on the current range while the layout changes).
  applySettings(event) {
    if (event) this.settingsValue = event.detail.settings
    const { renderer } = this.view
    const { gap, inlineSize } = MARGINS[this.settingsValue.margins] ?? MARGINS.normal
    renderer.setAttribute("gap", gap)
    renderer.setAttribute("max-inline-size", inlineSize)
    renderer.setStyles?.(this.bookStyles())
  }

  // Where to reopen the book: the exact CFI, else the place in the section of the href (native clients have no
  // CFI), else the book-wide fraction (the file may have changed), else the stored percentage, else the beginning.
  resumeTarget(view) {
    return this.quoteTarget(view, this.resumeValue).then(target => target ?? this.locatorTarget(view, this.resumeValue, this.resumePercentageValue))
  }

  // A highlight opens the book at its words (docs/decisions/0004-text-anchor.md): where its CFI leads, if they are there, else
  // where they are found. Native clients send no CFI.
  async quoteTarget(view, { href, text, locations }) {
    if (!text?.highlight) return null
    const documentOf = async index => { try { return await view.book.sections[index].createDocument() } catch { return null } }
    try {
      const cfi = locations?.cfi
      const stored = cfi && view.resolveNavigation(cfi)
      if (stored && await this.holds(stored, text.highlight, documentOf)) return cfi
      const place = await search(view.book, await sectionIndex(view.book, href) ?? stored?.index, text, locations?.progression, documentOf)
      return place && view.getCFI(place.index, place.range)
    } catch {
      return null
    }
  }

  async holds({ index, anchor }, highlight, documentOf) {
    try { return sameText(anchor(await documentOf(index)).toString(), highlight) } catch { return false }
  }

  // Opens a bookmark of the panel: same resolution as resuming, the beginning when nothing resolves.
  async goToLocator({ detail: { locator } }) {
    if (this.view) this.view.goTo(await this.locatorTarget(this.view, locator, 0) ?? { fraction: 0 })
  }

  async locatorTarget(view, locator, percentage) {
    const { cfi, progression, totalProgression } = locator.locations ?? {}
    // A CFI from an older version of the file can point past the last section: treat it as unresolved.
    if (cfi && view.book.sections[view.resolveNavigation(cfi)?.index]) return cfi
    const index = typeof progression === "number" ? await sectionIndex(view.book, locator.href) : null
    if (view.book.sections[index]) return this.sectionTarget(view, index, progression)
    const fraction = typeof totalProgression === "number" ? totalProgression : percentage
    return fraction > 0 ? { fraction: Math.min(1, fraction) } : null
  }

  // A place inside a section, as the fraction of the book that the engine understands. The end of a section is also the
  // start of the next one, so stay just before it. A section outside the reading order has no length: open its start,
  // by its name since the engine takes the number 0 for no place at all.
  sectionTarget(view, index, progression) {
    const [ start, end ] = view.getSectionFractions().slice(index, index + 2)
    return end > start ? { fraction: start + Math.min(progression, 0.9999) * (end - start) } : view.book.sections[index].id || index
  }

  // Colors come from the app theme (the reader chrome and the book always match). Size and font override
  // the book's own CSS with !important, including fixed px sizes: ponytail: block-level text elements
  // inherit the base size, so a book's small print (footnotes in a div, say) is scaled with the body.
  // Many books justify their text: without hyphens it is full of holes on a phone.
  bookStyles() {
    const css = getComputedStyle(this.element)
    const paper = css.getPropertyValue("--paper").trim() || "Canvas"
    const ink = css.getPropertyValue("--ink").trim() || "CanvasText"
    const accent = css.getPropertyValue("--accent").trim() || "LinkText"
    const { font, font_size: size } = this.settingsValue
    const family = FONTS[font]
    // The book lives in its own (blob:) document: the self-hosted OpenDyslexic file is declared there too, by absolute URL.
    const fontFace = font === "dyslexic" ? `@font-face { font-family: "OpenDyslexic"; src: url("${new URL(this.dyslexicUrlValue, location.href).href}") format("woff2"); }\n      ` : ""
    return `${fontFace}html { background: ${paper} !important; color: ${ink} !important; font-size: ${BASE_FONT_SIZE * (size || 100) / 100}px !important; line-height: 1.6; font-family: ${FONTS.serif}; }
      body, p, li, dd, dt, blockquote, td, th, div { font-size: inherit !important; }
      html { -webkit-hyphens: auto; hyphens: auto; }
      h1, h2, h3, h4, h5, h6, pre { -webkit-hyphens: manual; hyphens: manual; }
      body, body *:not(a):not(img):not(svg) { color: inherit !important; background-color: transparent !important; }
      ${family ? `body, body *:not(pre):not(code):not(kbd):not(samp):not(tt) { font-family: ${family} !important; }` : ""}
      a:any-link { color: ${accent} !important; }
      ::highlight(reader-search) { background-color: ${accent}; color: ${paper}; }
      img, svg { max-width: 100%; height: auto; }`
  }

  publishToc(toc) {
    this.hasToc = toc?.length > 0
    this.dispatch("toc", { detail: { toc: toc ?? [] } })
  }

  relocated({ index, fraction, size, range, reason }) {
    // Resizing, restyling and selecting text move nothing.
    if (this.held === "there" && ![ "anchor", "selection" ].includes(reason)) this.held = null
    const location = this.view.lastLocation ?? {}
    const sections = this.view.book.sections
    const section = sections[index]
    const total = location.fraction ?? (index + fraction) / sections.length
    const isEpub = typeof section?.id === "string"
    const title = location.tocItem?.label?.trim() || undefined

    const locator = {
      href: isEpub ? section.id : `section/${index}`,
      type: isEpub ? "application/xhtml+xml" : "text/html",
      ...(title && { title }),
      locations: {
        progression: fraction,
        totalProgression: total,
        ...(location.location && { position: location.location.current + 1 }),
        cfi: location.cfi
      }
    }
    this.show(title, total)
    // span: share of the section one page covers, to tell whether a bookmark is on the current page.
    // held: shown by peek(), not read.
    this.dispatch("relocate", { detail: { locator, tocItem: location.tocItem, span: size ?? 0, index, range, reason, held: Boolean(this.held) } })
  }

  show(chapter, total) {
    const percent = Math.round(total * 100)
    this.percentTarget.textContent = percent
    this.barTarget.setAttribute("aria-valuenow", percent)
    this.fillTarget.style.width = `${percent}%`
    const label = chapter ?? (this.hasToc ? "" : this.noTocValue)
    this.chapterTarget.textContent = label
    this.footChapterTarget.textContent = label
    this.announcerTarget.textContent = this.announceValue.replace("{chapter}", chapter ?? "").replace("{percent}", percent)

    const { renderer } = this.view
    const rtl = this.view.book.dir === "rtl"
    this.leftTarget.disabled = rtl ? renderer.atEnd : renderer.atStart
    this.rightTarget.disabled = rtl ? renderer.atStart : renderer.atEnd
  }

  keydown(event) {
    if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return
    if (!this.view || this.element.querySelector("dialog[open]")) return
    // Arrow keys and Home/End edit text in the note field.
    if (event.target.closest?.("input, textarea, select")) return
    if (event.target.closest?.("button, a, input, select, textarea") && [ " ", "Enter" ].includes(event.key)) return

    const actions = {
      ArrowLeft: () => this.view.goLeft(),
      ArrowRight: () => this.view.goRight(),
      b: () => this.dispatch("toggle-bookmark"),
      PageUp: () => this.view.prev(),
      PageDown: () => this.view.next(),
      " ": () => event.shiftKey ? this.view.prev() : this.view.next(),
      Home: () => this.view.renderer.goTo({ index: 0 }),
      End: () => this.view.renderer.goTo({ index: this.view.book.sections.length - 1, anchor: 1 })
    }
    const action = actions[event.key]
    if (!action) return
    event.preventDefault()
    action()
  }

  fail(error) {
    this.loadingTarget.hidden = true
    this.footerTarget.hidden = true
    if (error?.status === 404) this.errorTextTarget.textContent = this.errorTextTarget.dataset.notFound
    this.errorTarget.hidden = false
    this.errorTarget.querySelector("a")?.focus()
  }
}
