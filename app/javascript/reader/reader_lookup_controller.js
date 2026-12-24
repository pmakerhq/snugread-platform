import { Controller } from "@hotwired/stimulus"

// A dictionary is for a word or a short expression, not for a sentence.
const MAX_WORDS = 4
const MAX_LENGTH = 60
const RETRY = 4000
// A server that is down behind its proxy is as far away as no network.
const UNREACHABLE = [ 502, 503, 504 ]

// Looks the selected word up on the server (docs/design-system/components/DictionarySheet.md). The word can be corrected in the sheet.
// Dictionaries stay on the server: without network the sheet says so and asks again until it answers.
export default class extends Controller {
  static targets = [ "word", "frame", "loading", "failed", "offline" ]
  static values = { url: String, action: String }

  select({ detail: { text } }) {
    this.word = text.replace(/\s+/g, " ")
    document.getElementById(this.actionValue).hidden = this.word.length > MAX_LENGTH || this.word.split(" ").length > MAX_WORDS
  }

  // The sheet opened.
  start() {
    this.wordTarget.value = this.word.replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{M}\p{N}]+$/gu, "")
    this.look()
  }

  submit(event) {
    event.preventDefault()
    this.look()
  }

  // The button that was pressed leaves with its banner.
  retry() {
    this.wordTarget.focus()
    this.look()
  }

  look() {
    this.settled()
    this.asked = this.wordTarget.value
    this.frameTarget.replaceChildren(this.loadingTarget.content.cloneNode(true))
    this.load()
  }

  load() {
    const src = `${this.urlValue}?${new URLSearchParams({ word: this.asked })}`
    if (this.frameTarget.src === new URL(src, location).href) this.frameTarget.reload()
    else this.frameTarget.src = src
  }

  // An answer came, or a new question.
  settled() {
    clearTimeout(this.timer)
    this.failedTarget.hidden = this.offlineTarget.hidden = true
  }

  // No network, else signed out or too many requests.
  fail(event) {
    event.preventDefault()
    const { response } = event.detail
    const offline = !response || UNREACHABLE.includes(response.status)
    clearTimeout(this.timer)
    this.frameTarget.replaceChildren()
    this.offlineTarget.hidden = !offline
    this.failedTarget.hidden = offline
    if (offline) this.timer = setTimeout(() => this.frameTarget.closest("dialog").open && this.load(), RETRY)
  }

  disconnect() { clearTimeout(this.timer) }
}
