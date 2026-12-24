import { Controller } from "@hotwired/stimulus"
import { PdfText, ReflowableText, unmark } from "./book_text"

const PANEL = "search_panel"
const TYPING = 300
const FIRST = 10
const MORE = 100

// Scripts whose words are often a single character.
const SHORT_WORDS = /[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}]/u

// Search in the open book (docs/design-system/components/SearchPanel.md). Results arrive while the rest of the book
// is read, grouped by chapter, and stop at the furthest page the reader reached unless they ask for the whole book.
// Going to a result does not move the reading position: see peek() in the reader controllers.
export default class extends Controller {
  static targets = [ "panel", "query", "whole", "summary", "progress", "count", "stop", "status", "empty", "emptyText", "more", "results", "chapter", "result" ]
  static values = { language: String, progress: String, matches: Object, more: Object, page: String, none: String, noneRead: String }

  connect() {
    this.keydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.keydown)
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    this.stop()
  }

  // The engine opened the book.
  attach({ detail: { view, pdf } }) {
    this.book = view ? new ReflowableText(view) : new PdfText(pdf)
    view?.addEventListener("load", ({ detail: { doc } }) => doc.addEventListener("keydown", this.keydown))
  }

  relocated({ detail }) {
    if (detail.held) return
    unmark()
    this.book?.read(detail)
  }

  // "/" and Ctrl or Cmd+F open the search. Ctrl or Cmd+F again, with the search open, is the browser's own.
  keydown(event) {
    const find = (event.ctrlKey || event.metaKey) && !event.altKey && !event.shiftKey && event.key.toLowerCase() === "f"
    const slash = event.key === "/" && !event.ctrlKey && !event.metaKey && !event.altKey && !event.target.closest?.("input, textarea, select")
    if (event.defaultPrevented || !this.book || !(find || slash) || document.querySelector("dialog[open]")) return

    event.preventDefault()
    this.dispatch("open-panel", { prefix: "reader", detail: { panel: PANEL } })
    this.queryTarget.select()
  }

  type() {
    this.stop()
    this.timer = setTimeout(() => this.search(), TYPING)
  }

  submit(event) {
    event.preventDefault()
    this.search()
  }

  // The empty state offers the pages the reader has not read.
  searchWhole() {
    this.wholeTarget.checked = true
    this.queryTarget.focus()
    this.search()
  }

  async search() {
    this.stop()
    unmark()
    const query = this.queryTarget.value.replace(/[\s\p{Cf}]+/gu, " ").trim()
    this.clear()
    if (!this.book || query.length < (SHORT_WORDS.test(query) ? 1 : 2)) return

    const { signal } = this.searching = new AbortController()
    this.show({ progress: 0 })
    try {
      for await (const { progress, results } of this.book.search(query, { whole: this.whole, language: this.language, signal })) {
        this.add(results)
        this.show({ progress })
      }
    } catch (error) {
      console.error(error)
    }
    if (!signal.aborted) this.finish()
  }

  // Keeps what was found.
  stop() {
    clearTimeout(this.timer)
    this.searching?.abort()
    this.searching = null
  }

  cancel() {
    this.stop()
    this.finish()
    this.queryTarget.focus()
  }

  finish() {
    this.searching = null
    this.show({})
    this.emptyTarget.hidden = this.total > 0
    this.emptyTextTarget.textContent = this.whole ? this.noneValue : this.noneReadValue
    this.moreTarget.hidden = this.whole
    this.statusTarget.textContent = this.total > 0 ? this.countTarget.textContent : this.emptyTextTarget.textContent
  }

  clear() {
    this.total = 0
    this.groups = []
    this.resultsTarget.replaceChildren()
    this.emptyTarget.hidden = true
    this.statusTarget.textContent = ""
    this.show({})
  }

  show({ progress }) {
    const running = progress !== undefined
    this.stopTarget.hidden = this.progressTarget.hidden = !running
    this.summaryTarget.hidden = !running && !this.total
    if (running) this.progressTarget.textContent = `${this.total ? "· " : ""}${this.progressValue.replace("{percent}", Math.round(progress * 100))}`
    this.countTarget.textContent = this.total ? this.plural(this.matchesValue, this.total) : ""
  }

  // ---- Results ----

  add(results) {
    this.total += results.length
    for (const result of results) {
      let group = this.groups.at(-1)
      if (group?.id !== result.chapter.id) this.groups.push(group = this.build(result.chapter))
      group.results.push(result)
    }
    for (const group of new Set(this.groups.slice(-results.length))) if (group.shown < group.results.length) this.fill(group, FIRST)
  }

  build({ id, label }) {
    const element = this.chapterTarget.content.firstElementChild.cloneNode(true)
    const [ title, list, more ] = element.children
    const group = { id, results: [], shown: 0, count: title.lastElementChild, list, more }
    title.firstElementChild.textContent = label?.trim() || title.firstElementChild.textContent
    more.addEventListener("click", () => {
      const next = group.shown
      this.fill(group, group.shown + MORE)
      list.children[next].firstElementChild.focus()
    })
    this.resultsTarget.append(element)
    return group
  }

  fill(group, size) {
    const { results, list, more, count } = group
    const rows = results.slice(group.shown, Math.max(size, group.shown)).map(result => this.row(result))
    list.append(...rows)
    group.shown += rows.length
    count.textContent = results.length.toLocaleString(document.documentElement.lang)
    more.hidden = group.shown === results.length
    more.textContent = this.plural(this.moreValue, results.length - group.shown)
  }

  row(result) {
    const element = this.resultTarget.content.firstElementChild.cloneNode(true)
    const button = element.firstElementChild
    const [ text, page ] = button.children
    text.append(result.before, Object.assign(document.createElement("mark"), { textContent: result.match }), result.after)
    if (result.page) page.textContent = this.pageValue.replace("{page}", result.page)
    else page.remove()
    button.addEventListener("click", () => this.go(button, result))
    return element
  }

  go(button, { target }) {
    this.resultsTarget.querySelector("[aria-current]")?.removeAttribute("aria-current")
    button.setAttribute("aria-current", "true")
    this.panelTarget.close()
    this.dispatch("jump")
    this.dispatch("peek", { prefix: "reader", detail: { target } })
  }

  plural(forms, count) {
    const { lang } = document.documentElement
    const form = forms[new Intl.PluralRules(lang).select(count)] ?? forms.other
    return form.replace("{count}", count.toLocaleString(lang))
  }

  get whole() { return !this.hasWholeTarget || this.wholeTarget.checked }

  get language() {
    try { return Intl.getCanonicalLocales(this.languageValue)[0] ?? "en" } catch { return "en" }
  }
}
