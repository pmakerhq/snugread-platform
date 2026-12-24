import { Controller } from "@hotwired/stimulus"

// Panels of the reader (contents, settings, tools and the panel of each tool): one is open at a time, and
// closing the last one gives the focus back to the page, so the arrow keys turn it again. A panel is a
// <dialog> with an id, opened by a button (`reader-tools#open` with a panel param) or by a
// `reader:open-panel` event (`{ panel }`). The panel then receives `reader-tools:opened`, with the details of the event.
export default class extends Controller {
  static targets = [ "page" ]

  open({ params, detail }) {
    const panel = document.getElementById(params.panel ?? detail.panel)
    if (!panel || panel.open) return

    this.close()
    panel.showModal()
    this.dispatch("opened", { target: panel, detail: detail || {} })
  }

  close() {
    this.element.querySelectorAll("[popover]:popover-open").forEach(popover => popover.hidePopover())
    this.element.querySelectorAll("dialog[open]").forEach(dialog => dialog.close())
  }

  // `close` does not bubble: caught in the capture phase, after the browser restored the focus.
  closed() {
    if (!this.element.querySelector("dialog[open]")) this.pageTarget.focus({ preventScroll: true })
  }
}
