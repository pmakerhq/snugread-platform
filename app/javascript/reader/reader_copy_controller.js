import { Controller } from "@hotwired/stimulus"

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
    const copied = await this.write()
    const message = copied ? this.copiedValue : this.failedValue
    this.show(message)
    this.statusTarget.textContent = message
  }

  show(label) { this.buttonTarget.lastElementChild.textContent = label }

  async write() {
    try {
      await navigator.clipboard.writeText(this.text)
      return true
    } catch { // Not offered over plain HTTP, which many home servers use.
      return this.writeWithCommand()
    }
  }

  writeWithCommand() {
    let written = false
    const fill = event => {
      event.preventDefault()
      event.clipboardData.setData("text/plain", this.text)
      written = true
    }
    document.addEventListener("copy", fill, { once: true })
    document.execCommand("copy")
    document.removeEventListener("copy", fill)
    return written
  }
}
