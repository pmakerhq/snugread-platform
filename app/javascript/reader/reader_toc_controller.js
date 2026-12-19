import { Controller } from "@hotwired/stimulus"

// Renders the engine's table of contents (nested) in the drawer, marks the current chapter and asks
// the reader to jump to the chosen entry. With no entries, the TOC button stays hidden.
export default class extends Controller {
  static targets = [ "button", "list" ]

  load({ detail: { toc } }) {
    this.items = new Map()
    this.listTarget.replaceChildren(...(toc.length ? [ this.build(toc) ] : []))
    this.buttonTarget.hidden = toc.length === 0
  }

  highlight({ detail: { tocItem } }) {
    this.current?.removeAttribute("aria-current")
    this.current = this.items?.get(tocItem?.id)
    this.current?.setAttribute("aria-current", "location")
  }

  select(event) {
    this.dispatch("goto", { detail: { href: event.currentTarget.dataset.href } })
  }

  build(entries) {
    const list = document.createElement("ol")
    list.className = "sr-drawer__list"
    for (const entry of entries) {
      const item = document.createElement("li")
      const button = document.createElement("button")
      button.type = "button"
      button.className = "sr-drawer__item"
      button.textContent = entry.label?.trim() || entry.href
      button.dataset.href = entry.href
      button.dataset.action = "reader-toc#select dialog#close"
      item.append(button)
      if (entry.subitems?.length) item.append(this.build(entry.subitems))
      list.append(item)
      this.items.set(entry.id, button)
    }
    return list
  }
}
