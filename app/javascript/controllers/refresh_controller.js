import { Controller } from "@hotwired/stimulus"

// Reloads its <turbo-frame> every few seconds while the tab is visible. Skips a beat while focus is
// inside the frame (a keyboard user would lose their place) and keeps expanded <details> open.
export default class extends Controller {
  static values = { interval: { type: Number, default: 5000 } }

  connect() {
    this.timer = setInterval(() => this.refresh(), this.intervalValue)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  refresh() {
    if (document.hidden || this.element.contains(document.activeElement)) return

    const open = [...this.element.querySelectorAll("details[open][id]")].map((details) => details.id)
    this.element.addEventListener("turbo:frame-render", () => {
      open.forEach((id) => document.getElementById(id)?.setAttribute("open", ""))
    }, { once: true })
    if (this.element.src) this.element.reload()
    else this.element.src = window.location.href
  }
}
