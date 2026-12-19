import { Controller } from "@hotwired/stimulus"

// Submits the form when a control changes; the submit button stays as the no-JS fallback.
// With a delay (ms), quick successive changes (ticking several checkboxes) send one request.
export default class extends Controller {
  static targets = ["button"]
  static values = { delay: { type: Number, default: 0 } }

  connect() {
    this.buttonTargets.forEach((button) => (button.hidden = true))
  }

  disconnect() {
    clearTimeout(this.timeout)
  }

  submit() {
    clearTimeout(this.timeout)
    if (this.delayValue > 0) {
      this.timeout = setTimeout(() => this.element.requestSubmit(), this.delayValue)
    } else {
      this.element.requestSubmit()
    }
  }
}
