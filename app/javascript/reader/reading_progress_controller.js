import { Controller } from "@hotwired/stimulus"
import { catchUp, credentials, userId } from "../offline/page"
import { book } from "../offline/reader"
import { flush, positionBody, recordPosition } from "../offline/outbox"
import { listen, now, revise } from "../offline/store"

const INTERVAL = 5000
const FAILURES_BEFORE_NOTICE = 3
const ALMOST_READ = 0.8
// Browsers refuse a larger body on a request that outlives its page.
const MAX_KEEPALIVE = 60000

// Reflowable books locate by CFI, PDFs and comics by page (and how far down it, for a comic that scrolls). An audiobook
// goes on while the page stays: its time counts too.
const placeOf = ({ locations = {} }) => {
  const page = locations.cfi ?? (locations.position && `${locations.position}@${locations.progression ?? 0}`)
  return locations.fragments ? `${page}${locations.fragments}` : page
}

// Saves the reading position announced by `reader:relocate`: on this device at once, and on the server at most once every
// 5 seconds (trailing), and when the tab is hidden or closed. Never blocks reading. Without network the position waits on
// the device (app/javascript/offline/outbox.js) and a pill says so; "not saved" only shows when the server refuses it.
export default class extends Controller {
  static targets = [ "error", "offline" ]
  static values = { url: String }

  connect() {
    this.baseline = true
    this.failures = 0
    this.lastSentAt = 0
    this.hide = () => document.visibilityState === "hidden" && this.leave()
    this.leaveNow = () => this.leave()
    document.addEventListener("visibilitychange", this.hide)
    addEventListener("pagehide", this.leaveNow)
    // The service worker sends too.
    this.stopListening = listen(({ type, state }) => { if (type === "outbox" && state) this.offlineTarget.hidden = state !== "offline" })
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.hide)
    removeEventListener("pagehide", this.leaveNow)
    this.stopListening()
    this.leave()
    clearTimeout(this.timer)
  }

  async relocated({ detail: { locator, reason, held } }) {
    // The page was laid out again around the same place (fonts loaded, window resized): the reader did not move.
    if (reason === "anchor") return
    if (held) return // Shown, not read: a search result, a note.

    const place = placeOf(locator)
    // The first position is where the book opened (resumed or start): not a reading action.
    if (this.baseline) {
      this.baseline = false
      this.lastPlace = place
      return
    }
    if (place && place === this.lastPlace) return

    this.lastPlace = place
    this.timer ??= setTimeout(() => this.save(), Math.max(0, this.lastSentAt + INTERVAL - Date.now()))
    await this.record({ locator, percentage: locator.locations?.totalProgression ?? 0, at: now() })
  }

  async record(position) {
    // Until IndexedDB answers, what a closing tab sends.
    this.position = { trail: [ position ], ...position }
    try {
      this.position = await recordPosition(userId(), book, position)
      this.stored = true
    } catch (error) {
      console.error(error)
      this.stored = false
    }
  }

  async save() {
    this.timer = null
    this.lastSentAt = Date.now()
    const { position } = this
    const state = this.stored === false ? await this.sendDirectly() : (await flush(credentials())).state
    if (state === "sent" && this.position === position) this.position = null
    this.failures = state === "refused" ? this.failures + 1 : 0
    this.errorTarget.hidden = this.failures < FAILURES_BEFORE_NOTICE
    this.offlineTarget.hidden = state !== "offline"
    if (this.failures) this.timer ??= setTimeout(() => this.save(), INTERVAL)
    // The next volume can be kept now.
    if (state === "sent" && position?.percentage >= ALMOST_READ && !this.almostRead) {
      this.almostRead = true
      catchUp()
    }
  }

  // The tab is going away: everything that waits for this book in one request that outlives it. The answer is lost, so the
  // positions stay on the device and are sent again; the server counts them once.
  leave() {
    clearTimeout(this.timer)
    this.timer = null
    const { position } = this
    if (!position?.trail.length) return

    this.position = null
    if (this.stored) revise("positions", [ userId(), book ], record => record && { ...record, attempted: position.at }).catch(() => {})
    this.put(position).catch(() => {})
  }

  async sendDirectly() {
    if (!this.position) return "sent"
    const { position } = this
    const ok = await this.put(position).then(response => response.ok, () => false)
    return ok ? "sent" : "refused"
  }

  put(position) {
    const body = JSON.stringify(positionBody(position))
    const { token } = credentials()
    return fetch(this.urlValue, {
      method: "PUT",
      keepalive: body.length < MAX_KEEPALIVE,
      credentials: "same-origin",
      redirect: "manual",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": token, "X-SnugRead-User": userId() },
      body
    })
  }
}
