import { Controller } from "@hotwired/stimulus"

const POLL = 4000
// A server that is down behind its proxy is as far away as no network.
const UNREACHABLE = [ 502, 503, 504 ]

// A panel about what was read so far. It is loaded each time it opens, never kept: the reader may have gone back
// since. While the reading assistant works, the frame around the waiting line is loaded again every few seconds. So is
// the whole panel while it says that there is no network, until it opens.
export default class extends Controller {
  static targets = [ "body", "error", "frame", "loading", "offline", "status", "waiting" ]
  static values = { url: String, nameUrl: String }

  open({ detail: { name } }) {
    this.places = {}
    this.load(name ? `${this.nameUrlValue}?${new URLSearchParams({ name })}` : this.urlValue)
  }

  retry() { this.load(this.url) }

  load(url) {
    this.url = url
    this.show(this.loadingTarget)
    this.frameTarget.removeAttribute("src") // the same address again is loaded too
    this.frameTarget.src = url
  }

  failed(event) {
    event.preventDefault()
    const { response } = event.detail
    if (response && !UNREACHABLE.includes(response.status)) return this.show(this.errorTarget)
    if (this.frameTarget.querySelector("[data-no-network]")) return

    const focused = this.frameTarget.contains(document.activeElement)
    this.url = this.frameTarget.src // what was asked for, a name of the list for instance
    this.show(this.offlineTarget)
    this.frameTarget.querySelector("[data-no-network]").dataset.url = this.url
    if (focused) this.frameTarget.querySelector("[data-focus]").focus({ preventScroll: true })
  }

  show(template) {
    this.frameTarget.replaceChildren(template.content.cloneNode(true))
    this.announce(this.frameTarget)
  }

  // The button is disabled while the request leaves, which takes the focus away.
  submitting() { this.focused = true }

  // Before a frame changes: what the reader opened, where the focus is and how far they scrolled.
  rendering({ target }) {
    this.opened = [ ...target.querySelectorAll("details[open]") ].map(details => details.id)
    this.focused ||= target.contains(document.activeElement)
    if (target === this.frameTarget) this.places[this.url] = this.bodyTarget.scrollTop
  }

  rendered({ target }) {
    this.opened?.forEach(id => target.querySelector(`#${id}`)?.setAttribute("open", ""))
    if (target === this.frameTarget) {
      this.url = target.src
      this.bodyTarget.scrollTop = this.places[this.url] ?? 0
    }
    if (this.focused && !target.contains(document.activeElement)) target.querySelector("[data-focus]")?.focus({ preventScroll: true })
    this.focused = false
    this.announce(target)
  }

  // A status region only speaks when its text changes.
  announce(content) {
    const text = content.querySelector("[data-announce]")?.textContent.trim() ?? ""
    if (text !== this.statusTarget.textContent) this.statusTarget.textContent = text
  }

  waitingTargetConnected(element) {
    element.timer = setInterval(() => {
      if (document.hidden || !this.element.open) return

      const frame = element.closest("turbo-frame")
      if (frame.src?.endsWith(element.dataset.url)) frame.reload()
      else frame.src = element.dataset.url
    }, POLL)
  }

  waitingTargetDisconnected(element) { clearInterval(element.timer) }
}
