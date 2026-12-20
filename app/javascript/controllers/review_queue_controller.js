import { Controller } from "@hotwired/stimulus"

// Review queue shortcuts: j and k move between cards, a accepts and r rejects the focused card (its
// buttons carry data-review-key and aria-keyshortcuts). Typing in a field or a dialog is left alone.
// After a card is answered and removed, focus moves to the card that took its place.
export default class extends Controller {
  static targets = ["card"]

  keydown(event) {
    if (event.defaultPrevented || event.metaKey || event.ctrlKey || event.altKey) return
    if (event.target.closest?.("input, textarea, select, [contenteditable], dialog")) return

    if (event.key === "j" || event.key === "k") {
      event.preventDefault()
      this.move(event.key === "j" ? 1 : -1)
    } else if (event.key === "a" || event.key === "r") {
      const card = this.current
      const button = card?.querySelector(`[data-review-key="${event.key}"]`)
      if (!button) return
      event.preventDefault()
      this.answered = this.cardTargets.indexOf(card)
      button.click()
    }
  }

  cardTargetDisconnected() {
    if (this.answered === undefined) return
    const cards = this.cardTargets
    const next = cards[Math.min(this.answered, cards.length - 1)]
    this.answered = undefined
    if (next) this.focus(next)
  }

  move(step) {
    const cards = this.cardTargets
    if (cards.length === 0) return
    const index = cards.indexOf(this.current)
    this.focus(cards[Math.min(Math.max(index + step, 0), cards.length - 1)])
  }

  focus(card) {
    card.focus()
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    card.scrollIntoView({ block: "nearest", behavior: reduce ? "auto" : "smooth" })
  }

  get current() {
    return this.cardTargets.find((card) => card.contains(document.activeElement))
  }
}
