import { Controller } from "@hotwired/stimulus"

// The share line under a note in the popover: a Turbo Frame rendered by the server for the note that is open.
export default class extends Controller {
  static targets = [ "frame", "offline" ]
  static values = { url: String }

  show({ detail: { annotation } }) {
    this.annotation = annotation
    const id = annotation?.note ? annotation.id : null
    this.element.hidden = !id
    this.offlineTarget.hidden = true
    this.frameTarget.replaceChildren()
    this.frameTarget.removeAttribute("src") // the same note again is loaded too
    if (id) this.frameTarget.src = `${this.urlValue}/${id}/share`
  }

  // The button that was pressed is gone: the keyboard goes on from the one, or the field, in its place.
  loaded() {
    // It may have been shared from the list, or another device: an edit says what its author was looking at.
    if (this.annotation) this.annotation.shared = Boolean(this.frameTarget.querySelector("[data-shared]"))
    if (this.element.contains(this.pressed)) return
    if (this.pressed) this.frameTarget.querySelector("input:not([type=hidden]), button")?.focus()
    this.pressed = null
  }

  // The list of highlights says it too.
  changed({ detail }) {
    this.pressed = detail.formSubmission.submitter
    document.querySelector("turbo-frame#annotations_list")?.reload()
  }

  // Sharing needs the server: a note written offline stays private until its author shares it.
  failed(event) {
    event.preventDefault()
    this.offlineTarget.hidden = false
  }
}
