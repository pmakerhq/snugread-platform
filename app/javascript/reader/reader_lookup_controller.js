import { Controller } from "@hotwired/stimulus"

// A dictionary is for a word or a short expression, not for a sentence.
const MAX_WORDS = 4
const MAX_LENGTH = 60

// Looks the selected word up on the server (docs/design-system/components/DictionarySheet.md). The word can be corrected in the sheet.
export default class extends Controller {
  static targets = [ "word", "frame", "loading", "failed" ]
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

  look() {
    this.frameTarget.replaceChildren(this.loadingTarget.content.cloneNode(true))
    this.failedTarget.hidden = true
    const src = `${this.urlValue}?${new URLSearchParams({ word: this.wordTarget.value })}`
    if (this.frameTarget.src === new URL(src, location).href) this.frameTarget.reload()
    else this.frameTarget.src = src
  }

  // Offline, signed out, too many requests.
  fail(event) {
    event.preventDefault()
    this.frameTarget.replaceChildren()
    this.failedTarget.hidden = false
  }
}
