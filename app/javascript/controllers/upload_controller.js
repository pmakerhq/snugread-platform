import { Controller } from "@hotwired/stimulus"
import { Upload } from "tus-js-client"

const TRANSFERS = 4
const ADDITIONS = 2
// A file only fails after about six minutes without any progress.
const RETRY_DELAYS = [ 0, 1000, 3000, 5000, 10000, 20000, 30000, 60000, 60000, 60000, 60000, 60000 ]
const MAX_FAILED_ADDITIONS = 60 // five seconds apart

// Uploads files in chunks (tus), then asks the server to add each one to the library and fills the
// result list from the JSON answer. The next file leaves without waiting for that. Without JavaScript
// the form posts every file at once.
export default class extends Controller {
  static targets = [ "form", "zone", "input", "submit", "list", "template" ]
  static values = { url: String, endpoint: String, chunkSize: Number, maxSize: Number, tooLarge: String, networkError: String, bookUrl: String }

  connect() {
    this.queue = [] // files to send
    this.received = [] // files the server has, to add to the library
    this.sending = 0
    this.adding = 0
    this.submitTarget.hidden = true
    this.beforeUnload = (event) => {
      if (this.queue.length + this.received.length + this.sending + this.adding > 0) event.preventDefault()
    }
    window.addEventListener("beforeunload", this.beforeUnload)
  }

  disconnect() {
    window.removeEventListener("beforeunload", this.beforeUnload)
  }

  enter(event) {
    event.preventDefault()
    this.zoneTarget.dataset.dragover = "true"
  }

  over(event) {
    event.preventDefault()
  }

  leave(event) {
    if (!this.zoneTarget.contains(event.relatedTarget)) delete this.zoneTarget.dataset.dragover
  }

  drop(event) {
    event.preventDefault()
    delete this.zoneTarget.dataset.dragover
    this.add(event.dataTransfer.files)
  }

  pick() {
    this.add(this.inputTarget.files)
    this.inputTarget.value = ""
  }

  add(files) {
    Array.from(files).forEach((file) => {
      const item = this.templateTarget.content.firstElementChild.cloneNode(true)
      item.querySelector("[data-upload-name]").textContent = file.name
      item.querySelector("[data-upload-size]").textContent = this.humanSize(file.size)
      item.querySelector("[data-upload-progress]").setAttribute("aria-label", `${file.name}`)
      this.listTarget.append(item)
      if (file.size > this.maxSizeValue) this.finish(item, "error", this.tooLargeValue)
      else this.queue.push({ file, item })
    })
    this.next()
  }

  next() {
    while (this.sending < TRANSFERS && this.queue.length > 0) this.send(this.queue.shift())
    while (!this.paused && this.adding < ADDITIONS && this.received.length > 0) this.addToLibrary(this.received.shift())
  }

  // The file waits its turn again instead of failing.
  retryLater(entry) {
    this.received.unshift(entry)
    if (this.paused) return
    this.paused = true
    setTimeout(() => { this.paused = false; this.next() }, 5000)
  }

  send(entry) {
    this.sending++
    this.transfer(entry)
      .then(() => this.received.push(entry))
      .catch(() => this.finish(entry.item, "error", this.networkErrorValue))
      .finally(() => { this.sending--; this.next() })
  }

  addToLibrary(entry) {
    this.adding++
    this.store(entry)
      .catch(() => this.finish(entry.item, "error", this.networkErrorValue))
      .finally(() => { this.adding--; this.next() })
  }

  // tus retries a failed chunk from where the server stopped.
  transfer(entry) {
    return new Promise((resolve, reject) => {
      const upload = new Upload(entry.file, {
        endpoint: this.endpointValue,
        chunkSize: this.chunkSizeValue,
        storeFingerprintForResuming: false,
        retryDelays: RETRY_DELAYS,
        // Unlike the default, also waits for the network to come back.
        onShouldRetry: (error) => {
          const status = error.originalResponse?.getStatus() || 0
          return status < 400 || status >= 500 || [ 409, 423, 429 ].includes(status)
        },
        onProgress: (sent, total) => { if (total) this.progress(entry.item, Math.round((sent / total) * 100)) },
        onError: reject,
        onSuccess: () => {
          entry.uploadId = upload.url.split("/").pop()
          resolve()
        }
      })
      upload.start()
    })
  }

  // Adds the received file to the library. Asking again is safe when the answer got lost (network cut, proxy
  // timeout): the server gives the same one. It limits uploads per minute (429), and says when it is still
  // busy with this file (423).
  async store(entry) {
    const request = fetch(this.urlValue, {
      method: "POST",
      headers: {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content
      },
      body: JSON.stringify({ upload_id: entry.uploadId, filename: entry.file.name })
    })
    const response = await request.catch(() => null)
    if ([ 423, 429 ].includes(response?.status)) return this.retryLater(entry)
    if (!response || response.status >= 500) {
      entry.failures = (entry.failures || 0) + 1
      if (entry.failures < MAX_FAILED_ADDITIONS) return this.retryLater(entry)
      throw new Error("The server does not answer")
    }
    const body = await response.json()
    const state = { created: "done", duplicate: "duplicate" }[body.status] || "error"
    this.finish(entry.item, state, body.message || this.networkErrorValue, body.book_id)
  }

  progress(item, percent) {
    const bar = item.querySelector("[data-upload-progress]")
    if (!bar) return
    bar.setAttribute("aria-valuenow", percent)
    bar.querySelector(".sr-progress__fill").style.width = `${percent}%`
  }

  finish(item, state, message, bookId) {
    item.className = `sr-upload sr-upload--${state}`
    item.querySelectorAll("[data-state]").forEach((icon) => { icon.classList.toggle("hidden", icon.dataset.state !== state) })
    item.querySelector("[data-upload-meta]").textContent = message
    const link = item.querySelector("[data-upload-link]")
    if (link && bookId) {
      link.href = this.bookUrlValue.replace("BOOK_ID", bookId)
      link.hidden = false
    }
    item.querySelector("[data-upload-progress]")?.remove()
  }

  humanSize(bytes) {
    const units = [ "B", "KB", "MB", "GB" ]
    let index = 0
    while (bytes >= 1024 && index < units.length - 1) { bytes /= 1024; index++ }
    return `${bytes.toFixed(index === 0 ? 0 : 1)} ${units[index]}`
  }
}
