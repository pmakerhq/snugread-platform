import { Controller } from "@hotwired/stimulus"
import { Upload } from "tus-js-client"

// Uploads each file in chunks (tus), two files at a time, then asks the server to add it to the
// library and fills the result list from the JSON answer. Without JavaScript the form posts every
// file at once.
export default class extends Controller {
  static targets = [ "form", "zone", "input", "submit", "list", "template" ]
  static values = { url: String, endpoint: String, chunkSize: Number, maxSize: Number, tooLarge: String, networkError: String, bookUrl: String }

  connect() {
    this.queue = []
    this.running = 0
    this.submitTarget.hidden = true
    this.beforeUnload = (event) => {
      if (this.running + this.queue.length > 0) event.preventDefault()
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
    while (!this.paused && this.running < 2 && this.queue.length > 0) this.send(this.queue.shift())
  }

  // The server limits uploads per minute (429): the file waits its turn again instead of failing.
  retryLater(entry) {
    this.queue.unshift(entry)
    if (this.paused) return
    this.paused = true
    setTimeout(() => { this.paused = false; this.next() }, 5000)
  }

  send(entry) {
    this.running++
    const work = entry.uploadId ? this.store(entry) : this.transfer(entry).then(() => this.store(entry))
    work
      .catch(() => this.finish(entry.item, "error", this.networkErrorValue))
      .finally(() => { this.running--; this.next() })
  }

  // tus retries a failed chunk from where the server stopped.
  transfer(entry) {
    return new Promise((resolve, reject) => {
      const upload = new Upload(entry.file, {
        endpoint: this.endpointValue,
        chunkSize: this.chunkSizeValue,
        storeFingerprintForResuming: false,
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

  // Adds the received file to the library.
  async store(entry) {
    const response = await fetch(this.urlValue, {
      method: "POST",
      headers: {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content
      },
      body: JSON.stringify({ upload_id: entry.uploadId, filename: entry.file.name })
    })
    if (response.status === 429) return this.retryLater(entry)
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
