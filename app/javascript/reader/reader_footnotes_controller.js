import { Controller } from "@hotwired/stimulus"
import { answers, noteAt, referenceKind } from "./book_notes"

const GAP = 8

// Notes open in a popover next to their reference, drawn by the book's own document so that its images and formatting
// are there (docs/design-system/components/NotePopover.md). A link that is not a note, or a note that cannot be read, works
// as any other link of the book.
export default class extends Controller {
  static targets = [ "popover", "content", "title" ]
  static values = { label: String }

  connect() {
    this.dismiss = event => { if (!this.popoverTarget.contains(event.target)) this.hide() }
    this.escape = event => {
      if (event.key !== "Escape" || !this.open) return
      event.preventDefault()
      this.close()
    }
    document.addEventListener("pointerdown", this.dismiss)
    document.addEventListener("keydown", this.escape)
  }

  disconnect() {
    document.removeEventListener("pointerdown", this.dismiss)
    document.removeEventListener("keydown", this.escape)
    this.release()
  }

  attach({ detail: { view, styles } }) {
    if (view.isFixedLayout) return
    this.view = view
    this.styles = styles
    view.addEventListener("link", event => this.follow(event))
    view.addEventListener("load", ({ detail: { doc } }) => {
      doc.addEventListener("pointerdown", () => this.hide())
      doc.addEventListener("keydown", this.escape)
    })
  }

  get open() { return this.popoverTarget.matches(":popover-open") }

  async follow(event) {
    const { a, href } = event.detail
    const kind = referenceKind(a)
    if (!kind) return

    event.preventDefault()
    try {
      if (await this.show(a, href, kind)) return
    } catch (error) {
      console.error(error)
    }
    this.view.goTo(href)
  }

  // False when the link leads to something else than a note.
  async show(link, href, kind) {
    const target = await this.view.book.resolveHref(href)
    const section = this.view.book.sections[target?.index]
    if (!section) return false
    const note = noteAt(target.anchor(await section.createDocument()))
    if (!note || kind === "maybe" && !answers(note, link)) return false

    this.release()
    const src = await section.load()
    this.section = section
    this.target = target
    this.reference = link
    await this.draw(src)

    this.titleTarget.textContent = this.labelValue.replace("{label}", link.textContent.trim().replace(/^[[(]|[\])]$/g, "")).trim()
    this.popoverTarget.showPopover()
    this.fit()
    this.resized = new ResizeObserver(() => this.fit())
    this.resized.observe(this.frame.contentDocument.body)
    this.contentTarget.focus() // The arrow keys scroll a long note.
    return true
  }

  // The section of the note in a frame as closed as the page's own (no script runs under the policy of the reader),
  // then nothing of it but the note.
  async draw(src) {
    this.frame = document.createElement("iframe")
    // allow-scripts: WebKit needs it to send the events of the frame (https://bugs.webkit.org/show_bug.cgi?id=218086).
    this.frame.setAttribute("sandbox", "allow-same-origin allow-scripts")
    this.frame.title = this.element.dataset.frameTitle
    this.frame.className = "sr-note__frame"
    const loaded = new Promise(resolve => this.frame.addEventListener("load", resolve, { once: true }))
    this.frame.src = src
    this.contentTarget.replaceChildren(this.frame)
    // A frame in a closed popover still loads its document.
    await loaded

    const doc = this.frame.contentDocument
    const { language } = this.view
    doc.documentElement.lang ||= language.canonical ?? ""
    doc.documentElement.dir ||= language.direction ?? ""
    doc.body.replaceChildren(noteAt(this.target.anchor(doc)).extractContents())
    const style = doc.createElement("style")
    style.textContent = `${this.styles()}
      html, body { background: ${getComputedStyle(this.popoverTarget).backgroundColor} !important; margin: 0 !important; padding: 0 !important; height: auto !important; overflow: hidden; overflow-wrap: anywhere; }
      body > :first-child { margin-block-start: 0; } body > :last-child { margin-block-end: 0; }`
    doc.head.append(style)
    doc.addEventListener("keydown", this.escape)
    doc.addEventListener("click", event => this.followInside(event))
  }

  // Links inside the note: its way back closes it, the others lead away.
  followInside(event) {
    const link = event.target.closest("a[href]")
    if (!link) return
    event.preventDefault()
    const { book } = this.view
    const raw = link.getAttribute("href")
    const href = this.section.resolveHref?.(raw) ?? raw
    if (book.isExternal?.(href)) {
      if (/^https?:/i.test(raw)) window.open(raw, "_blank", "noopener,noreferrer")
      return
    }
    const id = raw.split("#")[1]
    const back = id && this.reference.ownerDocument.getElementById(id)
    const isBack = back && (back.contains(this.reference) || this.reference.contains(back) || back.parentElement === this.reference.parentElement)
    this.close()
    if (!isBack) this.leave(book.resolveHref(href))
  }

  goToNote() {
    const { target } = this
    this.hide()
    this.leave(target)
  }

  async leave(resolving) {
    const target = await resolving
    if (!target) return
    this.dispatch("jump")
    this.dispatch("peek", { prefix: "reader", detail: { target } })
  }

  // Next to the reference, above it when there is no room below, and as high as the note up to its limit.
  fit() {
    if (!this.open) return
    this.frame.style.height = `${this.frame.contentDocument.documentElement.scrollHeight}px`
    const popover = this.popoverTarget
    const page = this.reference.ownerDocument.defaultView.frameElement.getBoundingClientRect()
    const rect = this.reference.getBoundingClientRect()
    const [ top, bottom ] = [ page.top + rect.top, page.top + rect.bottom ]
    const { offsetWidth: width, offsetHeight: height } = popover
    popover.style.left = `${Math.max(GAP, Math.min(page.left + rect.left - width / 2, innerWidth - width - GAP))}px`
    popover.style.top = `${bottom + GAP + height + GAP <= innerHeight ? bottom + GAP : Math.max(GAP, top - height - GAP)}px`
  }

  // Resizing and restyling announce the same place again: the note only follows its reference.
  relocated({ detail: { locator } }) {
    const { cfi } = locator?.locations ?? {}
    if (cfi === this.place) this.fit()
    else this.hide()
    this.place = cfi
  }

  // Closed by the reader: the focus goes back to the reference.
  close() {
    const { reference } = this
    this.hide()
    reference?.focus({ preventScroll: true })
  }

  hide() {
    if (this.open) this.popoverTarget.hidePopover()
  }

  release() {
    this.resized?.disconnect()
    this.contentTarget.replaceChildren()
    this.section?.unload?.()
    this.section = null
  }

  // Also when the tools close every popover.
  toggled({ newState }) {
    if (newState === "closed") this.release()
  }
}
