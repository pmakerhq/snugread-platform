import { Controller } from "@hotwired/stimulus"

// Puts keyboard focus back on the control that was just used after Turbo re-renders its list.
export default class extends Controller {
  connect() { this.element.focus() }
}
