import { Controller } from "@hotwired/stimulus"
import { copyText } from "./clipboard"

// Copies the selected passage. The button says "Copied" until the next selection.
export default class extends Controller {
  static targets = [ "button", "status" ]
  static values = { copied: String, failed: String }

  connect() {
    this.label = this.buttonTarget.lastElementChild.textContent
  }

  select({ detail: { text } }) {
    this.text = text
    this.show(this.label)
    this.statusTarget.textContent = ""
  }

  async copy() {
    const copied = await copyText(this.text)
    const message = copied ? this.copiedValue : this.failedValue
    this.show(message)
    this.statusTarget.textContent = message
  }

  show(label) { this.buttonTarget.lastElementChild.textContent = label }
}
