// The part of offline reading every page runs: who is signed in, the service worker, and when to catch up.
import { adopt, copiesOf, listen } from "./store"
import { flush } from "./outbox"

const PING = 15000
// A server that was down comes back without an "online" event, and a network that just came back is not always ready.
const FIRST_RETRY = 2000
const LAST_RETRY = 60000

const meta = name => document.querySelector(`meta[name="${name}"]`)?.content
// Read each time: Turbo changes the page after a sign-in without loading it again.
export const userId = () => Number(meta("snugread-user")) || null
export const credentials = () => ({ user: userId(), token: meta("csrf-token") })
// This page was kept on the device and may be older than what is known here.
export const isKept = () => document.documentElement.hasAttribute("data-offline")
// Caches and service workers only exist over HTTPS (and on localhost).
export const canKeep = () => "serviceWorker" in navigator && "caches" in window

export async function tellWorker(message) {
  const { active } = await navigator.serviceWorker.ready
  active.postMessage(message)
}

// Sends what waits, refreshes the kept books and goes on with the downloads.
export const catchUp = () => canKeep() ? tellWorker({ type: "catch-up" }) : flush(credentials())

export async function start() {
  if ("serviceWorker" in navigator) navigator.serviceWorker.register("/service-worker.js", { scope: "/" }).catch(console.error)
  addEventListener("online", () => catchUp())
  document.addEventListener("visibilitychange", () => document.visibilityState === "visible" && catchUp())
  let retry
  let delay = FIRST_RETRY
  addEventListener("online", () => { delay = FIRST_RETRY })
  listen(({ type, state }) => {
    if (type !== "outbox") return
    clearTimeout(retry)
    if (state !== "offline") delay = FIRST_RETRY
    else {
      retry = setTimeout(() => catchUp(), delay)
      delay = Math.min(delay * 2, LAST_RETRY)
    }
  })
  // After a visit that signed someone in.
  let known = userId()
  document.addEventListener("turbo:load", () => {
    if (userId() !== known) welcome()
    known = userId()
  })
  await welcome()
  if (canKeep()) nurseDownloads()
}

async function welcome() {
  try {
    if (userId()) await adopt(userId())
    catchUp()
  } catch (error) {
    // No IndexedDB: SnugRead works as it does online, and keeps nothing.
    console.error(error)
  }
}

// A browser stops a service worker that nobody talks to, even in the middle of a download.
async function nurseDownloads() {
  let timer
  const check = async () => {
    const downloading = userId() && (await copiesOf(userId())).some(({ job }) => job && !job.error && job.waiting !== "signed-out")
    if (downloading) timer ??= setInterval(() => tellWorker({ type: "work" }), PING)
    else timer = clearInterval(timer)
  }
  listen(({ type }) => type === "copies" && check())
  check()
}
