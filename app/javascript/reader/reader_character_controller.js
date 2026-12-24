import { Controller } from "@hotwired/stimulus"

// Opens the selected name in the characters panel. A name is a few words on one line, with a capital letter, or
// in a script without capitals.
export default class extends Controller {
  select({ detail: { text } }) {
    this.name = text.trim()
    const words = this.name.split(/\s+/)
    this.element.hidden = !(this.name.length <= 60 && words.length <= 5 && !/[\r\n]/.test(this.name) && /\p{Lu}|\p{Lo}/u.test(this.name))
  }

  open() {
    this.dispatch("open-panel", { prefix: "reader", detail: { panel: "characters_panel", name: this.name } })
  }
}
