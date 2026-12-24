import { Controller } from "@hotwired/stimulus"
import { credentials, userId } from "../offline/page"
import { flush, session } from "../offline/outbox"
import { copiesOf, forget, unsent } from "../offline/store"

// Signing out removes the books kept for this user on this device. What was not sent yet is sent first; when it cannot be,
// the reader is told and decides (dialog #sign_out_dialog).
export default class extends Controller {
  async submit(event) {
    if (this.ready || !userId()) return
    event.preventDefault()
    event.stopImmediatePropagation()
    try {
      if (!await this.clear()) return
    } catch (error) {
      // No IndexedDB: nothing was kept.
      console.error(error)
    }
    this.ready = true
    this.element.requestSubmit()
  }

  async clear() {
    const user = userId()
    if ((await copiesOf(user)).length || (await unsent(user)).count) {
      const { state } = await flush(credentials())
      const reachable = state !== "offline" && await session().then(() => true, ({ state }) => state === "signed-out")
      if (!reachable) return this.ask("offline")
    }

    const { count } = await unsent(user)
    if (count && !await this.ask("unsent", count)) return false
    await forget(user)
    return true
  }

  // Resolves to true when the reader signs out anyway.
  ask(reason, count) {
    const dialog = document.getElementById("sign_out_dialog")
    dialog.querySelectorAll("[data-reason]").forEach(part => { part.hidden = part.dataset.reason !== reason })
    if (count) {
      const text = dialog.querySelector("[data-one]")
      text.textContent = (count === 1 ? text.dataset.one : text.dataset.other).replace("{count}", count)
    }
    // The menu this button sits in is a dialog or a popover too.
    this.element.closest("dialog")?.close()
    dialog.returnValue = ""
    dialog.showModal()
    return new Promise(resolve => dialog.addEventListener("close", () => resolve(dialog.returnValue === "sign-out"), { once: true }))
  }
}
