import { Controller } from "@hotwired/stimulus"

// Menu button on a native popover (docs/design-system/components/DropdownMenu.md).
// The popover gives Enter/Space, Escape, click outside and focus return; this adds
// aria-expanded, Arrow Down to open, focus on the first item, and Arrow/Home/End between items.
export default class extends Controller {
  static targets = ["button", "menu"]

  toggled(event) {
    const open = event.newState === "open"
    this.buttonTarget.setAttribute("aria-expanded", open)
    if (open) this.items[0]?.focus()
  }

  openFromKey(event) {
    event.preventDefault()
    this.menuTarget.showPopover()
  }

  navigate(event) {
    if (event.key === "Tab") return this.menuTarget.hidePopover()

    const items = this.items
    const index = items.indexOf(document.activeElement)
    const next = { ArrowDown: index + 1, ArrowUp: index - 1, Home: 0, End: items.length - 1 }[event.key]
    if (next === undefined) return

    event.preventDefault()
    items[(next + items.length) % items.length].focus()
  }

  // Turbo caches the page before leaving it: store it closed.
  reset() {
    this.buttonTarget.setAttribute("aria-expanded", "false")
    this.menuTarget.hidePopover()
  }

  get items() {
    return [...this.menuTarget.querySelectorAll('[role="menuitem"]')]
  }
}
