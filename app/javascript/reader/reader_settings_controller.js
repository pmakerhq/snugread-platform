import { Controller } from "@hotwired/stimulus"

const SAVE_DELAY = 500

// Display settings sheet. A change applies at once (theme on the page, the rest on the open book through
// a `reader-settings:change` event) and is saved 500 ms later with a PATCH. A failed save keeps the local
// change and shows a notice. Font, size and margins are disabled for fixed-layout books.
export default class extends Controller {
  static targets = [ "form", "reflowable", "smaller", "larger", "size", "fontSize", "fixedNote", "error" ]
  static values = { url: String, steps: Array }

  connect() {
    this.syncSize()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.save()
  }

  submit(event) {
    event.preventDefault()
    this.change()
  }

  change() {
    this.dirty = true
    this.apply()
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.save(), SAVE_DELAY)
  }

  smaller() { this.step(-1) }
  larger() { this.step(1) }

  // Fixed-layout books ignore font, size and margins; the theme still applies to the chrome.
  layout({ detail: { fixed } }) {
    this.reflowableTargets.forEach(group => group.disabled = fixed)
    if (this.hasFixedNoteTarget) this.fixedNoteTarget.hidden = !fixed
  }

  step(direction) {
    const steps = this.stepsValue
    const current = this.nearestStep(Number(this.fontSizeTarget.value))
    const next = steps[Math.min(steps.length - 1, Math.max(0, steps.indexOf(current) + direction))]
    this.fontSizeTarget.value = next
    this.syncSize()
    this.change()
  }

  nearestStep(value) {
    return this.stepsValue.reduce((best, step) => Math.abs(step - value) < Math.abs(best - value) ? step : best)
  }

  syncSize() {
    if (!this.hasFontSizeTarget) return
    const size = Number(this.fontSizeTarget.value)
    const steps = this.stepsValue
    this.sizeTarget.textContent = `${size}%`
    this.smallerTarget.disabled = size <= steps[0]
    this.largerTarget.disabled = size >= steps[steps.length - 1]
  }

  values() {
    const data = new FormData(this.formTarget)
    const get = key => data.get(`reader_settings[${key}]`)
    return { theme: get("theme"), font: get("font"), margins: get("margins"), font_size: get("font_size") && Number(get("font_size")) }
  }

  apply() {
    const settings = this.values()
    const root = document.documentElement
    if (settings.theme === "system") delete root.dataset.theme
    else root.dataset.theme = settings.theme
    this.dispatch("change", { detail: { settings } })
  }

  async save() {
    this.timer = null
    if (!this.hasFormTarget || !this.dirty) return
    this.dirty = false
    const settings = Object.fromEntries(Object.entries(this.values()).filter(([ , value ]) => value != null))
    try {
      const response = await fetch(this.urlValue, {
        method: "PATCH",
        keepalive: true,
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body: JSON.stringify({ reader_settings: settings })
      })
      if (!response.ok) throw new Error(response.status)
      this.errorTarget.hidden = true
    } catch {
      this.errorTarget.hidden = false
    }
  }
}
