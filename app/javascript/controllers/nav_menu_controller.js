import Dialog from "@stimulus-components/dialog"

// The phone navigation sheet: the dialog controller plus aria-expanded on its menu button.
// The native "close" event covers Escape, the close button, the backdrop and Turbo visits.
export default class extends Dialog {
  static targets = ["dialog", "button"]

  connect() {
    super.connect()
    document.addEventListener("turbo:before-cache", this.forceClose)
  }

  disconnect() {
    super.disconnect()
    document.removeEventListener("turbo:before-cache", this.forceClose)
  }

  open() {
    super.open()
    this.buttonTarget.setAttribute("aria-expanded", "true")
  }

  closed() {
    this.buttonTarget.setAttribute("aria-expanded", "false")
  }
}
