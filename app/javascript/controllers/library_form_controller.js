import { Controller } from "@hotwired/stimulus"

// Shows the folder path only for external libraries and the write warning only when enabled.
// Without JavaScript every field stays visible and the server validates the combination.
export default class extends Controller {
  static targets = [ "external", "kind", "writable", "warning" ]

  connect() {
    this.toggle()
  }

  toggle() {
    const external = !this.hasKindTarget || this.kindTargets.some((radio) => radio.checked && radio.value === "external")
    this.externalTargets.forEach((element) => { element.hidden = !external })
    if (this.hasWarningTarget) this.warningTarget.hidden = !(external && this.hasWritableTarget && this.writableTarget.checked)
  }
}
