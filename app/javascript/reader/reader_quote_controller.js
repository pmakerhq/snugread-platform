import { Controller } from "@hotwired/stimulus"
import { copyText } from "./clipboard"
import { drawQuote } from "./quote_image"

// Shares the selected passage as an image or as text (docs/design-system/components/QuoteSheet.md). Drawn here, handed to the
// share sheet of the device or saved: nothing is sent to the server.
export default class extends Controller {
  static targets = [ "canvas", "cut", "shareImage", "download", "shareText", "copy", "status" ]
  static values = { title: String, author: String, covers: Array, filename: String, copied: String, failed: String }

  select({ detail: { text } }) { this.text = text }

  // The sheet opened.
  async draw() {
    const css = getComputedStyle(this.element)
    const color = name => css.getPropertyValue(`--${name}`).trim()
    this.statusTarget.textContent = ""
    this.canvasTarget.setAttribute("aria-label", this.credited)
    this.cutTarget.hidden = !await drawQuote(this.canvasTarget, {
      text: this.text, title: this.titleValue, author: this.authorValue, covers: this.coversValue,
      colors: { paper: color("paper"), ink: color("ink"), muted: color("ink-muted"), accent: color("accent") },
      fonts: { display: color("font-display"), sans: color("font-sans") }
    })
    const blob = await new Promise(resolve => this.canvasTarget.toBlob(resolve, "image/png"))
    this.file = new File([ blob ], this.filenameValue, { type: "image/png" })

    // The share sheet needs HTTPS, and takes no file on some desktops. Downloading and copying always work.
    const [ image, text ] = [ navigator.canShare?.({ files: [ this.file ] }) ?? false, Boolean(navigator.share) ]
    this.shareImageTarget.hidden = !image
    this.downloadTarget.classList.toggle("sr-btn--secondary", image)
    this.shareTextTarget.hidden = !text
    this.copyTarget.hidden = text
  }

  shareImage() { this.share({ files: [ this.file ] }) }
  shareText() { this.share({ text: this.credited }) }

  async share(data) {
    try {
      await navigator.share(data)
    } catch (error) {
      if (error.name !== "AbortError") this.statusTarget.textContent = this.failedValue
    }
  }

  download() {
    const link = document.createElement("a")
    link.href = URL.createObjectURL(this.file)
    link.download = this.filenameValue
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 1000)
  }

  async copy() {
    this.statusTarget.textContent = await copyText(this.credited) ? this.copiedValue : this.failedValue
  }

  get credited() { return `${this.text}\n\n${[ this.titleValue, this.authorValue ].filter(Boolean).join(", ")}` }
}
