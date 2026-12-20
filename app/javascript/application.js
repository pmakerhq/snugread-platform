// Entry point for the build script in your package.json
import "@hotwired/turbo-rails"
import "./controllers"

// A live page refresh (Books::LiveUpdates) carries no flash: keep the toasts already on screen.
addEventListener("turbo:before-morph-element", (event) => {
  if (event.target.id === "toasts" && !event.detail.newElement?.hasChildNodes()) event.preventDefault()
})

if ("serviceWorker" in navigator) {
  navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
}
