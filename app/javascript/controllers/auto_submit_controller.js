import { Controller } from "@hotwired/stimulus"

// Submits the form when a control changes; the submit button stays as the no-JS fallback.
export default class extends Controller {
  static targets = ["button"]

  connect() {
    this.buttonTargets.forEach((button) => (button.hidden = true))
  }

  submit() {
    this.element.requestSubmit()
  }
}
