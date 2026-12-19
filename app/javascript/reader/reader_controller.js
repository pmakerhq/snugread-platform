import { Controller } from "@hotwired/stimulus"
import "foliate-js/view.js"

// Mounts foliate-js on the book file, wires keyboard, touch and edge buttons, and announces each
// position with a `reader:relocate` event carrying a Readium locator (docs/decisions/0001-web-reader.md).
export default class extends Controller {
  static targets = [ "stage", "left", "right", "loading", "loadingPercent", "error", "errorText", "chapter", "footer", "footChapter", "percent", "bar", "fill", "announcer" ]
  static values = { fileUrl: String, announce: String, noToc: String, resume: Object, resumePercentage: Number }

  async connect() {
    this.keydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.keydown)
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
    this.view?.close()
  }

  goLeft() { this.view?.goLeft() }
  goRight() { this.view?.goRight() }

  goTo({ detail: { href } }) {
    this.view?.goTo(href)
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

    const { renderer } = view
    if (!matchMedia("(prefers-reduced-motion: reduce)").matches) renderer.setAttribute("animated", "")
    renderer.setAttribute("max-column-count", "1")
    renderer.setAttribute("gap", "6%")
    renderer.setAttribute("max-inline-size", "720px")
    renderer.setStyles?.(this.bookStyles())

    view.addEventListener("load", ({ detail: { doc } }) => doc.addEventListener("keydown", this.keydown))
    view.addEventListener("external-link", event => {
      event.preventDefault()
      const { href_ } = event.detail
      if (/^https?:/i.test(href_)) window.open(href_, "_blank", "noopener,noreferrer")
    })
    // Registered after the view's own listener, so view.lastLocation is already up to date.
    renderer.addEventListener("relocate", ({ detail }) => this.relocated(detail))

    this.publishToc(view.book.toc)
    await view.init({ lastLocation: this.resumeTarget(view), showTextStart: true })
    this.loadingTarget.hidden = true
    this.stageTarget.focus()
  }

  // Where to reopen the book: the exact CFI, else the book-wide fraction (the file may have changed, or
  // the locator may come from another reader), else the stored percentage, else the beginning.
  resumeTarget(view) {
    const { cfi, totalProgression } = this.resumeValue.locations ?? {}
    // A CFI from an older version of the file can point past the last section: treat it as unresolved.
    if (cfi && view.book.sections[view.resolveNavigation(cfi)?.index]) return cfi
    const fraction = typeof totalProgression === "number" ? totalProgression : this.resumePercentageValue
    return fraction > 0 ? { fraction: Math.min(1, fraction) } : null
  }

  // Book text follows the app colors; settings (font, size, theme) come with the display settings feature.
  bookStyles() {
    const css = getComputedStyle(this.element)
    const paper = css.getPropertyValue("--paper").trim() || "Canvas"
    const ink = css.getPropertyValue("--ink").trim() || "CanvasText"
    const accent = css.getPropertyValue("--accent").trim() || "LinkText"
    const font = css.getPropertyValue("--font-reading").trim() || "serif"
    return `html { background: ${paper}; color: ${ink}; font-family: ${font}; font-size: 20px; line-height: 1.6; }
      a:any-link { color: ${accent}; }
      img, svg { max-width: 100%; height: auto; }`
  }

  publishToc(toc) {
    this.hasToc = toc?.length > 0
    this.dispatch("toc", { detail: { toc: toc ?? [] } })
  }

  relocated({ index, fraction }) {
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
    this.dispatch("relocate", { detail: { locator, tocItem: location.tocItem } })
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
    if (event.target.closest?.("button, a, input, select, textarea") && [ " ", "Enter" ].includes(event.key)) return

    const actions = {
      ArrowLeft: () => this.view.goLeft(),
      ArrowRight: () => this.view.goRight(),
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
