import { Controller } from "@hotwired/stimulus"
import { sectionIndex } from "./section_index"
import { locate, quote, sameText } from "./text_quote"

const SVG = "http://www.w3.org/2000/svg"
const MAX_TEXT = 5000
const MIN_SELECTION = 2

// Highlight fill plus a solid underline in the same color, so color is never the only signal.
// ponytail: horizontal writing only; vertical text gets the same bars, upgrade with the engine's writingMode option.
const drawHighlight = (rects, { color }) => {
  const group = document.createElementNS(SVG, "g")
  group.style.fill = `var(--hl-${color})`
  for (const { left, top, width, height, bottom } of rects) {
    const fill = document.createElementNS(SVG, "rect")
    Object.entries({ x: left, y: top, width, height }).forEach(([name, value]) => fill.setAttribute(name, value))
    fill.style.fillOpacity = "0.3"
    const line = document.createElementNS(SVG, "rect")
    Object.entries({ x: left, y: bottom - 2, width, height: 2 }).forEach(([name, value]) => line.setAttribute(name, value))
    group.append(fill, line)
  }
  return group
}

// Highlights and notes on a reflowable book. Selecting text offers the popover; stored highlights are
// loaded as JSON, checked against the file (re-anchored by their text when the range no longer matches)
// and drawn with the engine's overlay API, which keeps them out of the book's DOM.
export default class extends Controller {
  static targets = [ "popover", "noteButton", "deleteButton", "noteForm", "noteField", "status", "panel" ]
  static values = { url: String, error: String, addNote: String, editNote: String }

  connect() {
    this.annotations = []
    this.byValue = new Map()
    this.docs = new Map()
    this.keydown = this.keydown.bind(this)
    this.pointerdown = this.pointerdown.bind(this)
    document.addEventListener("keydown", this.keydown)
    document.addEventListener("pointerdown", this.pointerdown)
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    document.removeEventListener("pointerdown", this.pointerdown)
    clearTimeout(this.selectionTimer)
  }

  // The engine view exists (dispatched by the reader before the first section loads).
  attach({ detail: { view } }) {
    this.view = view
    view.addEventListener("load", ({ detail: { doc } }) => this.watch(doc))
    view.addEventListener("create-overlay", ({ detail: { index } }) => this.drawSection(index))
    view.addEventListener("draw-annotation", ({ detail: { draw, annotation } }) => draw(drawHighlight, { color: annotation.record.color }))
    view.addEventListener("show-annotation", ({ detail: { value, index } }) => this.open(this.byValue.get(value), index))
    this.fetchAll()
  }

  // ---- Loading and drawing ----

  async fetchAll() {
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return
      this.annotations = await response.json()
      await Promise.all(this.annotations.map(annotation => this.anchor(annotation).catch(console.error)))
      this.drawAll()
      this.markMissing()
    } catch (error) {
      console.error(error)
    }
  }

  // Resolves where an annotation lives now. Stored CFI first; if there is none (native clients) or the text there
  // differs (the file changed), the quoted words: in the section of the href, then in the others, where the words
  // around them must match too. When nothing matches it stays "missing".
  async anchor(annotation) {
    annotation.missing = true
    const { href, text, locations } = annotation.locator
    const words = { ...text, highlight: text?.highlight || annotation.text }
    annotation.value = locations.cfi
    annotation.fraction = locations.totalProgression

    const stored = locations.cfi ? this.resolve(locations.cfi) : null
    if (stored && await this.holds(stored, words.highlight)) return this.found(annotation, stored.index)

    const home = await sectionIndex(this.view.book, href) ?? stored?.index
    const order = [ home, ...this.view.book.sections.keys() ].filter((index, at, all) => index != null && index >= 0 && all.indexOf(index) === at)
    for (const index of order) {
      const doc = await this.sectionDoc(index)
      const range = doc?.body && locate(doc.body, words, { progression: locations.progression, contextOnly: index !== home })
      if (range) {
        annotation.value = this.cfiFor(index, range, locations.cfi)
        return this.found(annotation, index)
      }
    }
  }

  async holds({ index, anchor }, highlight) {
    const doc = await this.sectionDoc(index)
    try { return sameText(anchor(doc).toString(), highlight) } catch { return false }
  }

  found(annotation, index) {
    annotation.index = index
    annotation.missing = false
    this.byValue.set(annotation.value, annotation)
  }

  cfiFor(index, range, fallback) {
    try { return this.view.getCFI(index, range) } catch { return fallback }
  }

  resolve(cfi) {
    try { return this.view.resolveNavigation(cfi) } catch { return null }
  }

  async sectionDoc(index) {
    if (!this.docs.has(index)) {
      const section = this.view.book.sections[index]
      this.docs.set(index, section?.createDocument ? Promise.resolve(section.createDocument()).catch(() => null) : null)
    }
    return this.docs.get(index)
  }

  drawAll() {
    for (const annotation of this.annotations) this.drawOne(annotation)
  }

  drawSection(index) {
    for (const annotation of this.annotations) if (annotation.index === index) this.drawOne(annotation)
  }

  // Sections that are not on screen have no overlay yet: the engine skips them, create-overlay draws them later.
  drawOne(annotation) {
    if (!annotation.missing) this.view.addAnnotation({ value: annotation.value, record: annotation }).catch(() => {})
  }

  erase(annotation) {
    this.view.deleteAnnotation({ value: annotation.value }).catch(() => {})
  }

  // Flags the panel entries whose place could not be found in this version of the file.
  markMissing() {
    for (const annotation of this.annotations) {
      const badge = this.element.querySelector(`[data-annotation-id="${annotation.id}"] [data-annotation-missing]`)
      if (badge) badge.hidden = !annotation.missing
    }
  }

  reloadPanel() {
    this.element.querySelector("turbo-frame#annotations_list")?.reload()
  }

  // ---- Panel ----

  jump(event) {
    event.preventDefault()
    const annotation = this.annotations.find(entry => entry.id === Number(event.currentTarget.closest("[data-annotation-id]").dataset.annotationId))
    if (!annotation) return
    this.panelTarget.querySelector("dialog")?.close()
    if (annotation.missing) {
      if (typeof annotation.fraction === "number") this.view.goTo({ fraction: annotation.fraction })
    } else {
      this.view.goTo(annotation.value)
    }
  }

  async remove(event) {
    const annotation = this.annotations.find(entry => entry.id === Number(event.currentTarget.dataset.annotationId))
    if (annotation) await this.destroy(annotation)
  }

  // ---- Selection and popover ----

  // Called for each section document the engine loads.
  watch(doc) {
    doc.addEventListener("selectionchange", () => {
      clearTimeout(this.selectionTimer)
      this.selectionTimer = setTimeout(() => this.offer(doc), 350)
    })
    doc.addEventListener("keydown", this.keydown)
    doc.addEventListener("pointerdown", () => this.close())
  }

  // The current selection of a section document as a creatable highlight, or null.
  selected(doc) {
    const selection = doc.getSelection()
    if (!selection || selection.isCollapsed || !selection.rangeCount) return null
    const range = selection.getRangeAt(0)
    if (range.toString().trim().length < MIN_SELECTION) return null
    const content = this.view.renderer.getContents().find(entry => entry.doc === doc)
    return content ? { doc, index: content.index, range: range.cloneRange() } : null
  }

  offer(doc) {
    const selection = this.selected(doc)
    if (selection) {
      this.show({ selection })
    } else if (this.pending) {
      this.close()
    }
  }

  // Opens the popover on an existing annotation (click on a highlight).
  open(annotation, index) {
    if (!annotation) return
    const content = this.view.renderer.getContents().find(entry => entry.index === index)
    const range = content && this.resolve(annotation.value)?.anchor(content.doc)
    if (range) this.show({ annotation, doc: content.doc, range })
  }

  show({ selection, annotation, doc, range }) {
    this.current = annotation ?? null
    this.pending = selection ?? null
    this.anchorDoc = selection?.doc ?? doc
    this.anchorRange = selection?.range ?? range
    this.hideNoteForm()
    this.statusTarget.textContent = ""
    this.syncControls()
    this.popoverTarget.showPopover()
    this.place()
  }

  place() {
    const frame = this.anchorDoc.defaultView.frameElement.getBoundingClientRect()
    const rect = this.anchorRange.getBoundingClientRect()
    const popover = this.popoverTarget
    const top = frame.top + rect.top
    const bottom = frame.top + rect.bottom
    const width = popover.offsetWidth
    const height = popover.offsetHeight
    const left = Math.max(8, Math.min(frame.left + rect.left, innerWidth - width - 8))
    popover.style.left = `${left}px`
    popover.style.top = `${top - height - 8 >= 8 ? top - height - 8 : Math.min(bottom + 8, innerHeight - height - 8)}px`
  }

  close() {
    if (!this.hasPopoverTarget || !this.popoverTarget.matches(":popover-open")) return
    const hadFocus = this.popoverTarget.contains(document.activeElement)
    this.popoverTarget.hidePopover()
    this.pending = null
    this.current = null
    if (hadFocus) this.element.querySelector("[data-reader-target='stage']")?.focus()
  }

  syncControls() {
    for (const swatch of this.popoverTarget.querySelectorAll("[data-color]")) {
      swatch.setAttribute("aria-pressed", String(this.current?.color === swatch.dataset.color))
    }
    this.deleteButtonTarget.hidden = !this.current
    const label = this.current?.note ? this.editNoteValue : this.addNoteValue
    this.noteButtonTarget.lastChild.textContent = label
  }

  // ---- Create, update, delete ----

  async pick({ currentTarget: { dataset: { color } } }) {
    if (this.pending) {
      await this.create(color)
    } else if (this.current && this.current.color !== color) {
      await this.update(this.current, { color })
    }
  }

  async editNote() {
    if (this.pending && !(await this.create("yellow"))) return
    if (!this.current) return
    this.noteFieldTarget.value = this.current.note ?? ""
    this.noteFormTarget.hidden = false
    this.noteFieldTarget.focus()
    this.place()
  }

  async saveNote(event) {
    event.preventDefault()
    if (await this.update(this.current, { note: this.noteFieldTarget.value.trim() || null })) this.hideNoteForm()
  }

  cancelNote() {
    this.hideNoteForm()
    this.popoverTarget.querySelector("[data-action~='reader-annotations#editNote']")?.focus()
  }

  hideNoteForm() {
    if (this.hasNoteFormTarget) this.noteFormTarget.hidden = true
  }

  removeCurrent() {
    if (this.current) this.destroy(this.current)
  }

  async create(color) {
    const { doc, index } = this.pending
    const { range, progression, text: words } = quote(doc.body, this.pending.range, MAX_TEXT)
    const section = this.view.book.sections[index]
    const location = this.view.lastLocation ?? {}
    const title = location.tocItem?.label?.trim()
    const isEpub = typeof section?.id === "string"
    const cfi = this.view.getCFI(index, range)
    const locator = {
      href: isEpub ? section.id : `section/${index}`,
      type: isEpub ? "application/xhtml+xml" : "text/html",
      ...(title && { title }),
      locations: { progression, ...(typeof location.fraction === "number" && { totalProgression: location.fraction }), cfi },
      text: words
    }
    const saved = await this.send("POST", this.urlValue, { text: words.highlight, color, locator })
    if (!saved) return null

    Object.assign(saved, { index, value: cfi, missing: false, fraction: locator.locations.totalProgression })
    this.annotations.push(saved)
    this.byValue.set(cfi, saved)
    this.drawOne(saved)
    doc.getSelection().removeAllRanges()
    this.pending = null
    this.current = saved
    this.syncControls()
    this.reloadPanel()
    return saved
  }

  async update(annotation, changes) {
    const saved = await this.send("PATCH", `${this.urlValue}/${annotation.id}`, changes)
    if (!saved) return null

    Object.assign(annotation, { color: saved.color, note: saved.note })
    this.drawOne(annotation)
    this.syncControls()
    this.reloadPanel()
    return annotation
  }

  async destroy(annotation) {
    if (!await this.send("DELETE", `${this.urlValue}/${annotation.id}`)) return
    this.erase(annotation)
    this.annotations = this.annotations.filter(entry => entry !== annotation)
    this.byValue.delete(annotation.value)
    if (this.current === annotation) this.close()
    this.reloadPanel()
  }

  // JSON request; null (and a role=status message in the popover) on failure.
  async send(method, url, body) {
    try {
      const response = await fetch(url, {
        method,
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body: body && JSON.stringify(body)
      })
      if (!response.ok) throw new Error(response.status)
      return response.status === 204 ? true : await response.json()
    } catch {
      this.statusTarget.textContent = this.errorValue
      return null
    }
  }

  // ---- Keyboard and dismissal ----

  keydown(event) {
    if (event.altKey || event.ctrlKey || event.metaKey || !this.view) return
    if (event.key === "Escape" && this.popoverTarget.matches(":popover-open")) {
      event.preventDefault()
      if (this.noteFormTarget.hidden) this.close()
      else this.cancelNote()
    } else if (event.key.toLowerCase() === "h" && !event.target.closest?.("input, textarea, select")) {
      this.highlightSelection(event)
    }
  }

  // `h` highlights the current selection in yellow and moves focus into the popover to change it.
  async highlightSelection(event) {
    const doc = this.view.renderer.getContents().map(entry => entry.doc).find(candidate => this.selected(candidate))
    if (!doc) return
    event.preventDefault()
    this.show({ selection: this.selected(doc) })
    if (await this.create("yellow")) this.popoverTarget.querySelector("[aria-pressed='true']")?.focus()
  }

  pointerdown(event) {
    if (!this.popoverTarget.contains(event.target)) this.close()
  }
}
