import { Controller } from "@hotwired/stimulus"

// Tells the server in which time zone "today" ends, and drops a refused book from what fits the time.
export default class extends Controller {
  static targets = ["zone", "fits"]

  zoneTargetConnected(input) {
    input.value = Intl.DateTimeFormat().resolvedOptions().timeZone
  }

  // Live updates morph the page (Books::LiveUpdates): the chosen time stays, like the answers of the frame next to it.
  keepChoice(event) {
    event.preventDefault()
  }

  refreshFits({ target }) {
    if (target.id === "tonight" && this.fitsTarget.src) this.fitsTarget.reload()
  }
}
