import { Controller } from "@hotwired/stimulus"

// A native <details> used as a menu: Escape closes it and returns focus to the summary,
// a click elsewhere closes it.
export default class extends Controller {
  close(event) {
    if (!this.element.open) return
    event.preventDefault()
    this.element.open = false
    this.element.querySelector("summary").focus()
  }

  clickOutside(event) {
    if (this.element.open && !this.element.contains(event.target)) this.element.open = false
  }
}
