import { Controller } from "@hotwired/stimulus"
import { passageText } from "./passage_text"

const SVG = "http://www.w3.org/2000/svg"
const CONTEXT = 30
const MAX_TEXT = 5000
const MAX_HIGHLIGHT_IN_LOCATOR = 1000
const MIN_SELECTION = 2

const normalize = text => text.replace(/\s+/g, " ").trim()
const textOf = root => {
  const range = root.ownerDocument.createRange()
  range.selectNodeContents(root)
  return range.toString()
}
const offsetOf = (root, node, offset) => {
  const range = root.ownerDocument.createRange()
  range.selectNodeContents(root)
  range.setEnd(node, offset)
  return range.toString().length
}
const rangeFromOffsets = (root, start, end) => {
  const doc = root.ownerDocument
  const range = doc.createRange()
  const walker = doc.createTreeWalker(root, NodeFilter.SHOW_TEXT)
  let position = 0
  let started = false
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const next = position + node.length
    if (!started && start < next) {
      range.setStart(node, start - position)
      started = true
    }
    if (started && end <= next) {
      range.setEnd(node, end - position)
      return range
    }
    position = next
  }
  return null
}

// First match of the highlighted text, preferring the one with the same surrounding words. With `contextOnly`,
// a match without these words does not count.
const findText = (doc, text, { contextOnly = false } = {}) => {
  // Native clients may send null for the parts they do not have.
  const [ before, highlight, after ] = [ text.before ?? "", text.highlight ?? "", text.after ?? "" ]
  const body = doc.body
  if (!body || !highlight || (contextOnly && !before && !after)) return null
  const full = textOf(body)
  let at = full.indexOf(before + highlight + after)
  if (at >= 0) at += before.length
  else if (!contextOnly) at = full.indexOf(highlight)
  return at >= 0 ? rangeFromOffsets(body, at, at + highlight.length) : null
}

const matches = (range, highlight) => {
  const expected = normalize(highlight)
  const actual = normalize(range.toString())
  return highlight.length >= MAX_HIGHLIGHT_IN_LOCATOR ? actual.startsWith(expected) : actual === expected
}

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
      await Promise.all(this.annotations.map(annotation => this.anchor(annotation)))
      this.drawAll()
      this.markMissing()
    } catch (error) {
      console.error(error)
    }
  }

  // Resolves where an annotation lives now. Stored range first; if the text there differs (the file
  // changed), search the text, the hinted section first; if nothing matches it stays "missing". Without a CFI
  // (native clients) the hint is the section of the href, and other sections must also match the surrounding words.
  async anchor(annotation) {
    const { cfi, totalProgression } = annotation.locator.locations
    const resolved = cfi ? this.resolve(cfi) : null
    const hint = cfi ? resolved?.index : await this.sectionIndex(annotation.locator.href)
    const order = [ hint, ...this.view.book.sections.keys() ].filter((index, at, all) => index != null && index >= 0 && all.indexOf(index) === at)
    const text = annotation.locator.text ?? {}
    annotation.value = cfi
    annotation.missing = true
    annotation.fraction = totalProgression

    for (const index of order) {
      const doc = await this.sectionDoc(index)
      if (!doc) continue
      let range = null
      if (resolved && index === hint) {
        try { range = resolved.anchor(doc) } catch { range = null }
        if (range && text.highlight && !matches(range, text.highlight)) range = null
      }
      const stored = range !== null
      range ??= findText(doc, text, { contextOnly: !cfi && index !== hint })
      if (!range) continue

      annotation.index = index
      annotation.value = stored ? cfi : this.cfiFor(index, range, cfi)
      annotation.missing = false
      this.byValue.set(annotation.value, annotation)
      return
    }
  }

  cfiFor(index, range, fallback) {
    try { return this.view.getCFI(index, range) } catch { return fallback }
  }

  resolve(cfi) {
    try { return this.view.resolveNavigation(cfi) } catch { return null }
  }

  // The section a locator href names (docs/decisions/0001-web-reader.md, 4.1), null when unknown.
  async sectionIndex(href) {
    const path = String(href).replace(/^\//, "")
    const { book } = this.view
    const index = book.sections.findIndex(({ id }, at) => (typeof id === "string" ? id : `section/${at}`) === path)
    if (index >= 0) return index
    // Percent-encoded path or fragment.
    try { return (await book.resolveHref(path))?.index ?? null } catch { return null }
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
    const text = range.toString()
    if (normalize(text).length < MIN_SELECTION) return null
    const content = this.view.renderer.getContents().find(entry => entry.doc === doc)
    return content ? { doc, index: content.index, range: range.cloneRange(), text } : null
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
    if (range) this.show({ annotation, doc: content.doc, index, range })
  }

  // The actions of the popover learn what they apply to from `reader:selection`, before it is placed: they may
  // show or hide themselves.
  show({ selection, annotation, doc, index, range }) {
    this.current = annotation ?? null
    this.pending = selection ?? null
    this.anchorDoc = selection?.doc ?? doc
    this.anchorRange = selection?.range ?? range
    this.hideNoteForm()
    this.statusTarget.textContent = ""
    this.syncControls()
    this.popoverTarget.showPopover()
    this.dispatch("selection", { prefix: "reader", detail: {
      doc: this.anchorDoc, index: selection?.index ?? index, range: this.anchorRange, text: passageText(this.anchorRange)
    } })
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
    const { doc, index, range, text } = this.pending
    const body = doc.body
    const full = textOf(body)
    const start = offsetOf(body, range.startContainer, range.startOffset)
    const end = start + text.length
    const section = this.view.book.sections[index]
    const location = this.view.lastLocation ?? {}
    const title = location.tocItem?.label?.trim()
    const isEpub = typeof section?.id === "string"
    const cfi = this.view.getCFI(index, range)
    const locator = {
      href: isEpub ? section.id : `section/${index}`,
      type: isEpub ? "application/xhtml+xml" : "text/html",
      ...(title && { title }),
      locations: { ...(typeof location.fraction === "number" && { totalProgression: location.fraction }), cfi },
      text: { before: full.slice(Math.max(0, start - CONTEXT), start), highlight: text.slice(0, MAX_HIGHLIGHT_IN_LOCATOR), after: full.slice(end, end + CONTEXT) }
    }
    const saved = await this.send("POST", this.urlValue, { text: text.slice(0, MAX_TEXT), color, locator })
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
