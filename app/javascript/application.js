// Entry point for the build script in your package.json
import "@hotwired/turbo-rails"
import "./controllers"

// The statistics count days and years where the reader is (ReaderTimeZone).
document.cookie = `time_zone=${encodeURIComponent(Intl.DateTimeFormat().resolvedOptions().timeZone)}; path=/; max-age=31536000; samesite=lax`

// A live page refresh (Books::LiveUpdates) carries no flash: keep the toasts already on screen.
addEventListener("turbo:before-morph-element", (event) => {
  if (event.target.id === "toasts" && !event.detail.newElement?.hasChildNodes()) event.preventDefault()
})

// Busy buttons (Button.md, "Loading"): Turbo disables the button that submitted a form; it also gets
// aria-busy and the layout's spinner (#sr_spinner) in place of its leading icon until the response.
function markBusy(button, busy) {
  if (!button?.isConnected) return
  button.querySelector(":scope > .sr-btn__spinner")?.remove()
  if (!busy) return button.removeAttribute("aria-busy")

  button.setAttribute("aria-busy", "true")
  const spinner = document.getElementById("sr_spinner")?.content.firstElementChild
  if (spinner && button.matches("button.sr-btn")) button.prepend(spinner.cloneNode(true))
}

addEventListener("turbo:submit-start", ({ detail }) => markBusy(detail.formSubmission.submitter, true))
addEventListener("turbo:submit-end", ({ detail }) => markBusy(detail.formSubmission.submitter, false))

if ("serviceWorker" in navigator) {
  navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
}
