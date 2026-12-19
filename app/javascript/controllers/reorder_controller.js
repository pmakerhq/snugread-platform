import { Controller } from "@hotwired/stimulus"

// Keyboard path for a sortable list: Move up / Move down buttons swap a row with its neighbour and
// announce the new position in a polite live region.
export default class extends Controller {
  static targets = ["list", "status"]

  up(event) { this.move(event, -1) }
  down(event) { this.move(event, 1) }

  move(event, step) {
    const button = event.currentTarget
    const row = button.closest("li")
    const sibling = step < 0 ? row.previousElementSibling : row.nextElementSibling
    if (!sibling || sibling.hidden) return

    step < 0 ? sibling.before(row) : sibling.after(row)
    button.focus()
    const rows = [...this.listTarget.children].filter((item) => !item.hidden)
    this.statusTarget.textContent = this.element.dataset.reorderMessage
      .replace("%{position}", rows.indexOf(row) + 1).replace("%{total}", rows.length)
  }
}
