import { Controller } from "@hotwired/stimulus"
import { canKeep, catchUp, isKept, userId } from "../offline/page"
import { cancelBook, keepBook, percentDone, removeBook, watchCopies } from "../offline/keeping"
import { discardRefused, getMeta, listen, positionsOf, setMeta, unsent } from "../offline/store"

const COVER_COLORS = 6

// The "On this device" page. Everything on it comes from this browser: the same page opens without network.
export default class extends Controller {
  static targets = [ "offline", "unsent", "unsentText", "refused", "refusedText", "unsupported", "empty", "browse", "content", "current", "list",
                     "space", "left", "gauge", "used", "next", "persist", "currentTemplate", "rowTemplate" ]
  static values = { texts: Object }

  connect() {
    this.offlineTarget.hidden = !isKept()
    this.browseTarget.hidden = isKept()
    if (!userId() || !canKeep()) {
      this.unsupportedTarget.hidden = false
      return
    }
    this.stopWatching = watchCopies(copies => this.show(copies))
    this.stopListening = listen(({ type }) => type === "outbox" && this.showWaiting())
    // The page kept for offline use goes back to the library as soon as it can, unless a book is opening: a reload would
    // cancel that.
    this.online = () => isKept() && !this.leaving && this.reload()
    this.leave = () => { this.leaving = true }
    addEventListener("online", this.online)
    addEventListener("beforeunload", this.leave)
    this.showWaiting()
    this.showOptions()
  }

  disconnect() {
    this.stopWatching?.()
    this.stopListening?.()
    removeEventListener("online", this.online)
    removeEventListener("beforeunload", this.leave)
  }

  // ---- Books ----

  async show(copies) {
    const positions = new Map((await positionsOf(userId())).map(position => [ position.book, position ]))
    this.emptyTarget.hidden = copies.length > 0
    this.contentTarget.hidden = copies.length === 0

    const ready = copies.filter(({ copy, job }) => copy && !job)
    const lastRead = copy => positions.get(copy.book)?.at ?? 0
    const current = ready.sort((a, b) => lastRead(b) - lastRead(a) || b.keptAt - a.keptAt)[0]
    const others = copies.filter(copy => copy !== current).sort((a, b) => Boolean(b.job) - Boolean(a.job) || lastRead(b) - lastRead(a) || a.title.localeCompare(b.title))

    this.currentTarget.hidden = !current
    if (current) this.update(this.currentTarget, current, positions, this.currentTemplateTarget)
    others.forEach((copy, index) => {
      let row = this.listTarget.querySelector(`[data-book="${copy.book}"]`)
      if (!row) {
        row = this.rowTemplateTarget.content.firstElementChild.cloneNode(true)
        row.dataset.book = copy.book
        this.cover(row.querySelector(".sr-book__cover"), copy)
      }
      if (this.listTarget.children[index] !== row) this.listTarget.insertBefore(row, this.listTarget.children[index] ?? null)
      this.fill(row, copy, positions.get(copy.book))
    })
    while (this.listTarget.children.length > others.length) this.listTarget.lastElementChild.remove()
    this.showSpace(copies)
  }

  update(section, copy, positions, template) {
    if (section.dataset.book !== String(copy.book)) {
      section.replaceChildren(template.content.cloneNode(true))
      section.dataset.book = copy.book
      const cover = section.querySelector(".sr-book__cover")
      cover.querySelector(".sr-book__generated").textContent = copy.title
      this.cover(cover, copy)
    }
    const position = positions.get(copy.book)
    this.fill(section, copy, position)
    const read = section.querySelector("[data-read]")
    read.href = this.readerPath(copy)
    read.querySelector("[data-read-text]").textContent = position?.percentage ? this.text("continue", { percent: this.percent(position) }) : this.textsValue.read
  }

  fill(element, copy, position) {
    const { title, author, job, bytes } = copy
    const titleElement = element.querySelector("[data-title]")
    titleElement.textContent = title
    titleElement.title = title
    if (titleElement.matches("a") && copy.copy) titleElement.href = this.readerPath(copy)

    const downloading = job && !job.error
    const size = !downloading ? bytes && this.size(bytes)
      : !job.total ? null
        : this.text("partOf", job.unit === "pages" ? { done: job.done, total: job.total } : { done: this.size(job.done), total: this.size(job.total) })
    const read = position?.percentage && this.text("percentRead", { percent: this.percent(position) })
    element.querySelector("[data-meta]").textContent = [ size, read, author ].filter(Boolean).join(" · ")

    const progress = element.querySelector("[data-progress]")
    if (progress) {
      progress.hidden = !downloading
      if (downloading) {
        const percent = percentDone(job)
        progress.setAttribute("aria-valuenow", percent)
        progress.querySelector(".sr-progress__fill").style.width = `${percent}%`
        progress.querySelector(".sr-progress__value").textContent = this.percent({ percentage: percent / 100 })
      }
    }
    const notice = job?.error ? this.textsValue[`error_${job.error}`] : downloading && job.waiting ? this.textsValue.waiting : copy.gone ? this.textsValue.gone : copy.outdated ? this.textsValue.outdated : ""
    const noticeElement = element.querySelector("[data-notice]")
    if (noticeElement) {
      noticeElement.hidden = !notice
      noticeElement.querySelector("[data-notice-text]").textContent = notice
    }
    const retry = element.querySelector("[data-retry]")
    if (retry) retry.hidden = !job?.error || job.error === "gone"
    const remove = element.querySelector("[data-remove]")
    remove.setAttribute("aria-label", this.text("remove", { title }))
    remove.title = remove.getAttribute("aria-label")
    element.copy = copy
  }

  // The service worker answers with the kept cover; without one the color stays.
  cover(element, copy) {
    element.style.background = `var(--cover-${copy.book % COVER_COLORS + 1})`
    if (!copy.copy || !copy.cover) return
    const image = new Image()
    image.alt = ""
    image.onload = () => element.replaceChildren(image)
    image.src = `/books/${copy.book}/kept_cover`
  }

  readerPath({ book }) { return `/books/${book}/reader` }

  copyOf(event) { return event.currentTarget.closest("[data-book]").copy }

  remove(event) {
    const { book, job } = this.copyOf(event)
    const row = event.currentTarget.closest("li")
    const next = row?.nextElementSibling ?? row?.previousElementSibling
    if (next) next.querySelector("[data-remove]").focus()
    if (job && !job.error) cancelBook(book)
    else removeBook(book)
  }

  retry(event) {
    const { book: id, title, author, format } = this.copyOf(event)
    keepBook({ id, title, author, format })
  }

  // ---- What waits to be sent ----

  async showWaiting() {
    const { count, refused } = await unsent(userId())
    const waiting = count - refused
    this.unsentTarget.hidden = waiting === 0
    this.unsentTextTarget.textContent = this.count("unsent", waiting)
    this.refusedTarget.hidden = refused === 0
    this.refusedTextTarget.textContent = this.count("refused", refused)
  }

  discard() { discardRefused(userId()) }

  // ---- Space and options ----

  async showSpace(copies) {
    const { quota, usage } = await navigator.storage?.estimate?.() ?? {}
    const used = copies.reduce((sum, { copy, bytes }) => sum + (copy ? bytes : 0), 0)
    this.usedTarget.textContent = this.text("used", { size: this.size(used) })
    this.spaceTarget.hidden = !quota
    if (!quota) return
    const percent = Math.min(100, usage / quota * 100)
    this.leftTarget.textContent = this.text("size", { size: this.size(Math.max(0, quota - usage)) })
    this.gaugeTarget.setAttribute("aria-valuenow", Math.round(percent))
    this.gaugeTarget.firstElementChild.style.width = `${percent}%`
  }

  async showOptions() {
    this.setNext(Boolean(await getMeta("keepNext")))
    this.persistTarget.hidden = !navigator.storage?.persisted || await navigator.storage.persisted()
  }

  async toggleNext() {
    const on = this.nextTarget.getAttribute("aria-checked") !== "true"
    this.setNext(on)
    await setMeta("keepNext", on)
    if (on) catchUp()
  }

  setNext(on) {
    this.nextTarget.setAttribute("aria-checked", on)
    this.nextTarget.querySelector(".sr-toggle__state").textContent = on ? this.nextTarget.dataset.on : this.nextTarget.dataset.off
  }

  async persist() {
    this.persistTarget.hidden = await navigator.storage.persist()
  }

  reload() { location.reload() }

  // ---- Words ----

  get language() { return document.documentElement.lang }

  text(name, values) {
    return this.textsValue[name].replace(/\{(\w+)\}/g, (_, key) => values[key])
  }

  count(name, count) { return this.text(`${name}${count === 1 ? "One" : "Other"}`, { count }) }

  percent({ percentage }) { return new Intl.NumberFormat(this.language, { style: "percent" }).format(percentage) }

  size(bytes) {
    const [ unit, divisor ] = [ [ "gigabyte", 1e9 ], [ "megabyte", 1e6 ] ].find(([ , size ]) => bytes >= size) ?? [ "kilobyte", 1e3 ]
    return new Intl.NumberFormat(this.language, { style: "unit", unit, maximumFractionDigits: 1 }).format(bytes / divisor)
  }
}
