import { Controller } from "@hotwired/stimulus"

// Selection mode on book lists, next to checkbox-select-all (which owns "select all"). Shows the action
// bar and the count, copies the checked ids into every dialog form, and fills the remove dialog.
export default class extends Controller {
  static targets = [ "checkbox", "status", "bar", "count", "ids", "summary", "titles", "readOnly", "readOnlyTitles", "removeButton" ]
  static values = {
    selectedOne: String, selectedOther: String, removeOne: String, removeOther: String,
    summaryOne: String, summaryOther: String, more: String
  }

  static TITLES_SHOWN = 10

  connect() { this.update() }

  // A live refresh morphs the page and resets the checkboxes: put the user's selection back.
  restore() {
    this.checkboxTargets.forEach(box => { box.checked = this.chosen.has(box.value) })
    this.update()
  }

  get selected() { return this.checkboxTargets.filter(box => box.checked) }

  update() {
    const selected = this.selected
    this.chosen = new Set(selected.map(box => box.value))
    const label = this.plural(selected.length, this.selectedOneValue, this.selectedOtherValue)

    this.barTarget.hidden = selected.length === 0
    this.countTarget.textContent = label
    this.statusTarget.textContent = selected.length ? label : ""
    this.idsTargets.forEach(container => {
      container.replaceChildren(...selected.map(box => this.hidden("bulk_operation[book_ids][]", box.value)))
    })
    if (this.hasSummaryTarget) this.fillRemoveDialog(selected)
  }

  clear() {
    this.checkboxTargets.forEach(box => { box.checked = false })
    this.element.querySelectorAll("[data-checkbox-select-all-target=checkboxAll]").forEach(box => { box.checked = false; box.indeterminate = false })
    this.update()
  }

  // Phone "More" menu: close it, then open the action's dialog; focus returns to the menu button when it closes.
  openDialog({ currentTarget, params: { dialog } }) {
    const menu = currentTarget.closest("details")
    menu.open = false
    menu.querySelector("summary").focus()
    document.getElementById(dialog).showModal()
  }

  // The dialog closes whatever the answer: the toast comes with the response.
  submitted(event) {
    event.target.closest("dialog")?.close()
    if (event.detail.success) {
      event.target.reset()
      this.clear()
    }
  }

  fillRemoveDialog(selected) {
    const removable = selected.filter(box => box.dataset.readOnly !== "true")
    const readOnly = selected.filter(box => box.dataset.readOnly === "true")
    const shown = removable.slice(0, this.constructor.TITLES_SHOWN).map(box => box.dataset.title)
    if (removable.length > shown.length) shown.push(this.moreValue.replace("%{count}", removable.length - shown.length))

    this.summaryTarget.textContent = this.plural(removable.length, this.summaryOneValue, this.summaryOtherValue)
    this.titlesTarget.replaceChildren(...shown.map(title => this.item(title)))
    this.readOnlyTarget.hidden = readOnly.length === 0
    this.readOnlyTitlesTarget.replaceChildren(...readOnly.map(box => this.item(box.dataset.title)))
    this.removeButtonTarget.disabled = removable.length === 0
    this.removeButtonTarget.lastChild.textContent = this.plural(removable.length, this.removeOneValue, this.removeOtherValue)
  }

  plural(count, one, other) { return count === 1 ? one : other.replace("%{count}", count) }

  hidden(name, value) {
    const input = document.createElement("input")
    Object.assign(input, { type: "hidden", name, value })
    return input
  }

  item(text) {
    const li = document.createElement("li")
    li.textContent = text
    return li
  }
}
