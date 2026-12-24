import { Controller } from "@hotwired/stimulus"

const INTERVAL = 5000
const FAILURES_BEFORE_NOTICE = 3

// Reflowable books locate by CFI, PDFs and comics by page (and how far down it, for a comic that scrolls).
const placeOf = ({ locations = {} }) => locations.cfi ?? (locations.position && `${locations.position}@${locations.progression ?? 0}`)

// Saves the reading position announced by `reader:relocate`: at most once every 5 seconds (trailing),
// and at once when the tab is hidden or closed. Never blocks reading; a failed save is retried on the
// next relocate and shows a discreet notice after 3 failures in a row.
export default class extends Controller {
  static targets = [ "error" ]
  static values = { url: String }

  connect() {
    this.baseline = true
    this.failures = 0
    this.lastSentAt = 0
    this.hide = () => document.visibilityState === "hidden" && this.flush()
    this.flushNow = () => this.flush()
    document.addEventListener("visibilitychange", this.hide)
    addEventListener("pagehide", this.flushNow)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.hide)
    removeEventListener("pagehide", this.flushNow)
    this.flush()
    clearTimeout(this.timer)
  }

  relocated({ detail: { locator, reason } }) {
    // The page was laid out again around the same place (fonts loaded, window resized): the reader did not move.
    if (reason === "anchor") return

    const place = placeOf(locator)
    // The first position is where the book opened (resumed or start): not a reading action.
    if (this.baseline) {
      this.baseline = false
      this.lastPlace = place
      return
    }
    if (place && place === this.lastPlace) return

    this.pending = locator
    if (!this.timer) this.timer = setTimeout(() => this.flush(), Math.max(0, this.lastSentAt + INTERVAL - Date.now()))
  }

  async flush() {
    clearTimeout(this.timer)
    this.timer = null
    const locator = this.pending
    if (!locator) return

    this.pending = null
    this.lastSentAt = Date.now()
    try {
      const response = await fetch(this.urlValue, {
        method: "PUT",
        keepalive: true,
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body: JSON.stringify({ locator, percentage: locator.locations?.totalProgression ?? 0 })
      })
      if (!response.ok) throw new Error(response.status)
      this.lastPlace = placeOf(locator)
      this.failures = 0
    } catch {
      this.failures++
      this.pending ??= locator
    }
    this.errorTarget.hidden = this.failures < FAILURES_BEFORE_NOTICE
  }
}
