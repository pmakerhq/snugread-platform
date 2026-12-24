import { Controller } from "@hotwired/stimulus"

const PAGES = 5
const placeOf = locator => locator?.locations.cfi ?? locator?.locations.position

// After a search result or a note opened away from the page, offers to go back to where the reader was. The offer
// leaves once they went back, said no, or read on for a few pages.
export default class extends Controller {
  static targets = [ "pill", "label", "results" ]
  static values = { percent: String, page: String }

  relocated({ detail: { locator, held } }) {
    // Resizing and restyling announce the same place again.
    if (placeOf(locator) === placeOf(this.last)) return
    if (!held) {
      this.last = locator
      if (this.origin && ++this.turned > PAGES) this.dismiss()
    } else if (!this.origin && this.last) {
      this.origin = this.last
      this.turned = 0
      this.show()
    }
  }

  // The list of results is one tap away when the jump came from it.
  fromResults() { this.resultsTarget.hidden = false }
  fromNote() { this.resultsTarget.hidden = true }

  back() {
    const locator = this.origin
    this.dismiss()
    this.dispatch("goto", { detail: { locator } })
  }

  dismiss() {
    this.origin = null
    this.pillTarget.hidden = true
  }

  show() {
    const { position, totalProgression, cfi } = this.origin.locations
    this.labelTarget.textContent = cfi === undefined ? this.pageValue.replace("{page}", position)
      : this.percentValue.replace("{percent}", Math.round(totalProgression * 100))
    this.pillTarget.hidden = false
  }
}
