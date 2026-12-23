// The service worker, loaded by /service-worker.js. It answers requests without network (docs/decisions/0006-offline-reading.md)
// and does the work that must not stop with a page: sending what was made offline, downloading kept books.
import { cacheName, copyOf, currentUser, PAGES, SHELL } from "./offline/store"
import { flush, Stop } from "./offline/outbox"
import { CHUNK, chunkKey, keep, keepNextVolumes, reconcile, refresh, work } from "./offline/copies"

const OFFLINE_URL = "/offline.html"
// A train at the edge of the network: past this delay, the kept page opens.
const PATIENCE = 4000

addEventListener("install", event => {
  event.waitUntil(caches.open(PAGES).then(cache => cache.add(OFFLINE_URL)))
  skipWaiting()
})

// Former page caches go; the caches of kept books stay.
addEventListener("activate", event => {
  event.waitUntil(
    caches.keys()
      .then(names => Promise.all(names.filter(name => name.startsWith("snugread-v") && name !== PAGES).map(name => caches.delete(name))))
      .then(() => clients.claim())
  )
})

// ---- Work ----

async function catchUp() {
  await reconcile(await currentUser())
  const { state } = await flush()
  if ([ "offline", "signed-out" ].includes(state)) throw new Stop(state)
  await refresh()
  await keepNextVolumes()
  await downloads()
}

// Without network, the browser is asked to call back when it returns, if it can.
const quietly = promise => promise.catch(error => {
  if (!(error instanceof Stop)) console.error(error)
  else if (error.state === "offline") return registration.sync?.register("catch-up").catch(() => {})
})

async function downloads() {
  if (await work() === "offline") throw new Stop("offline")
}

addEventListener("message", event => {
  const { type, user, book } = event.data
  if (type === "catch-up") event.waitUntil(quietly(catchUp()))
  if (type === "work") event.waitUntil(quietly(downloads()))
  if (type === "keep") event.waitUntil(quietly(keep(user, book).then(downloads)))
})

// Background Sync, where it exists: the browser calls when the network is back, even with every tab closed. An error makes
// it call again later.
addEventListener("sync", event => event.waitUntil(catchUp().catch(error => { if (error.state !== "signed-out") throw error })))

// ---- Answers ----

const BOOK = /^\/books\/(\d+)\/(file|reader|annotations|kept_cover|pages(?:\/\d+)?)$/

addEventListener("fetch", event => {
  const { request } = event
  if (request.method !== "GET") return
  const url = new URL(request.url)
  if (url.origin !== location.origin) return

  const [ , book, part ] = url.pathname.match(BOOK) ?? []
  if (url.pathname.startsWith("/assets/")) {
    if (!request.headers.has("range")) event.respondWith(cacheFirst(request))
  } else if (url.pathname.startsWith("/pdfjs/")) {
    event.respondWith(fetch(request).catch(async error => await caches.match(url.pathname, { cacheName: PAGES, ignoreVary: true }) ?? Promise.reject(error)))
  } else if (book) {
    event.respondWith(answer(request, url, Number(book), part))
  } else if (request.mode === "navigate") {
    event.respondWith(reachable(request).catch(shell))
  }
})

async function cacheFirst(request) {
  const cache = await caches.open(PAGES)
  const cached = await cache.match(request, { ignoreVary: true })
  if (cached) return cached

  const response = await fetch(request)
  if (response.ok) cache.put(request, response.clone())
  return response
}

// A server that is down behind its proxy is as far away as no network.
async function reachable(request) {
  const response = await fetch(request)
  if ([ 502, 503, 504 ].includes(response.status)) throw new Stop("offline")
  return response
}

async function keptCache(book) {
  try {
    const user = await currentUser()
    const record = user && await copyOf(user, book)
    const name = record?.copy && cacheName(user, book, record.copy)
    return name && await caches.has(name) ? { cache: await caches.open(name), size: record.format.startsWith("cb") ? 0 : record.bytes } : null
  } catch (error) {
    console.error(error)
    return null
  }
}

// The bytes of a kept book never change under its version, so they come from the device even with a network. Its pages come
// from the server when it answers in time.
async function answer(request, url, book, part) {
  const navigation = request.mode === "navigate"
  const kept = await keptCache(book)
  if (!kept) return navigation ? reachable(request).catch(shell) : fetch(request)

  if (part === "file") return file(request, book, kept)
  const cached = () => kept.cache.match(url.pathname + (part === "annotations" ? url.search : ""), { ignoreVary: true })
  if (part.startsWith("pages/") || part === "kept_cover") return await cached() ?? fetch(request)

  // Without network, or when the book is no longer on the server, the kept copy opens.
  const late = new Promise((_, reject) => { setTimeout(() => reject(new Stop("offline")), PATIENCE) })
  try {
    const response = await Promise.race([ reachable(request), late ])
    if (response.status === 404) throw new Stop("gone")
    return response
  } catch (error) {
    const response = await cached()
    if (!response) throw error
    return navigation ? markOffline(response) : markKept(response)
  }
}

// Tells the page that it was kept, and may show less than what is known here.
async function markOffline(response) {
  const html = (await response.text()).replace("<html", "<html data-offline")
  return new Response(html, { headers: response.headers })
}

const markKept = response => new Response(response.body, { headers: { "Content-Type": response.headers.get("Content-Type"), "X-SnugRead-Kept": "1" } })

async function shell() {
  const cached = await currentUser().catch(() => null) && await caches.match(SHELL, { cacheName: PAGES, ignoreVary: true })
  return cached ? markOffline(cached) : caches.match(OFFLINE_URL)
}

// The kept file, put together from its pieces: whole as a stream, or the range that PDF.js asks for.
async function file(request, book, { cache, size }) {
  const [ , from, to ] = request.headers.get("range")?.match(/^bytes=(\d+)-(\d*)$/) ?? []
  const type = (await cache.match(chunkKey(book, 0))).headers.get("Content-Type")
  const headers = { "Content-Type": type, "Accept-Ranges": "bytes" }
  const start = Number(from ?? 0)
  const end = Math.min(to ? Number(to) : size - 1, size - 1)
  if (start > end) return new Response(null, { status: 416, headers: { "Content-Range": `bytes */${size}` } })

  let position = start
  const body = new ReadableStream({
    async pull(controller) {
      const index = Math.floor(position / CHUNK)
      const chunk = await (await cache.match(chunkKey(book, index))).arrayBuffer()
      const offset = position - index * CHUNK
      const piece = new Uint8Array(chunk, offset, Math.min(chunk.byteLength - offset, end - position + 1))
      controller.enqueue(piece)
      position += piece.byteLength
      if (position > end) controller.close()
    }
  }, { highWaterMark: 0 })
  headers["Content-Length"] = end - start + 1
  if (from === undefined) return new Response(body, { headers })
  return new Response(body, { status: 206, headers: { ...headers, "Content-Range": `bytes ${start}-${end}/${size}` } })
}
