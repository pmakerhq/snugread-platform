import { Controller } from "@hotwired/stimulus"
import { book } from "../offline/reader"
import { userId } from "../offline/page"
import { samePlace, settleConflict } from "../offline/outbox"
import { listen, positionOf } from "../offline/store"

// Offers the position of another device when this one was read without network at the same time. The latest is the one
// kept; the other stays on offer, here and the next time the book opens, until the reader takes or dismisses it.
// Also asks to sign in again when the session ended while something waits to be sent.
export default class extends Controller {
  static targets = [ "toasts", "other", "somewhere", "mine", "signedOut" ]
  static values = { progress: Object, page: String, percent: String }

  connect() {
    this.stopListening = listen(({ type, state, book: changed }) => {
      if (type === "conflict" && changed === book) this.offer()
      if (type === "outbox" && state === "signed-out") this.askToSignIn()
    })
  }

  disconnect() {
    this.stopListening()
  }

  relocated({ detail: { locator, held } }) {
    if (held) return
    const opening = !this.here
    this.here = { locator, percentage: locator.locations?.totalProgression ?? 0 }
    if (opening) this.offer()
  }

  async offer() {
    if (!this.here || this.offered?.isConnected) return
    const conflict = (await positionOf(userId(), book).catch(console.error))?.conflict
    if (!conflict) return

    const { other, mine } = conflict
    const isHere = samePlace(other, this.here)
    const target = isHere ? mine : other
    if (samePlace(target, this.here)) return settleConflict(userId(), book)

    const template = isHere ? this.mineTarget : other.device_name ? this.otherTarget : this.somewhereTarget
    const time = new Date(target.at ?? target.read_at).toLocaleString(document.documentElement.lang, { dateStyle: "medium", timeStyle: "short" })
    this.offered = this.toast(template, { device: other.device_name, place: this.placeName(target), time })
    this.offered.querySelector("[data-go]").addEventListener("click", () => {
      this.dispatch("goto", { prefix: "reader-bookmark", detail: { locator: target.locator } })
      this.offered.remove()
    })
    // Taken or dismissed.
    this.offered.addEventListener("click", ({ target: clicked }) => clicked.closest("button") && settleConflict(userId(), book))
  }

  askToSignIn() {
    if (!this.asked) this.asked = this.toast(this.signedOutTarget)
  }

  toast(template, values = {}) {
    const toast = template.content.firstElementChild.cloneNode(true)
    const texts = document.createTreeWalker(toast, NodeFilter.SHOW_TEXT)
    while (texts.nextNode()) texts.currentNode.data = texts.currentNode.data.replace(/\{(\w+)\}/g, (_, name) => values[name] ?? "")
    this.toastsTarget.append(toast)
    return toast
  }

  placeName({ locator, percentage }) {
    const page = locator.locations?.position
    return page ? this.pageValue.replace("{number}", page) : this.percentValue.replace("{number}", Math.round(percentage * 100))
  }
}
