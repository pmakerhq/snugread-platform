// Downloads and refreshes the books kept on this device. Runs in the service worker, so it goes on when the page changes.
// A book is downloaded into a cache of its own, piece by piece: an interrupted download starts again where it stopped, and
// the copy only counts as kept once every piece is there and the server still has the same file.
import { announce, cacheName, changesOf, copiesOf, copyOf, currentUser, deleteCaches, exclusively, getMeta, PAGES, positionsOf, revise, setMeta, SHELL } from "./store"
import { forgetChange, learnPosition, session, Stop } from "./outbox"

// Pieces of a file: small enough to hold in memory on a phone, large enough to keep the number of requests low.
export const CHUNK = 4 * 1024 * 1024
const COMIC_PAGES_AT_ONCE = 4

class Failure extends Error {}
class Removed extends Error {}

export const chunkKey = (book, index) => `/books/${book}/file?part=${index}`

// The browser only says so on some devices; otherwise the connection counts as free.
export const metered = () => Boolean(navigator.connection && (navigator.connection.saveData || navigator.connection.metered || navigator.connection.type === "cellular"))

async function get(path, options = {}) {
  let response
  try {
    response = await fetch(path, { credentials: "same-origin", redirect: "manual", cache: "no-store", ...options })
  } catch {
    throw new Stop("offline")
  }
  if ([ 429, 502, 503, 504 ].includes(response.status)) throw new Stop("offline")
  if (response.type === "opaqueredirect" || response.status === 401) throw new Stop("signed-out")
  if (!response.ok) throw new Failure(response.status === 404 ? "gone" : "server")
  return response
}

const put = async (cache, key, response) => {
  try {
    await cache.put(key, response)
  } catch (error) {
    throw error.name === "QuotaExceededError" ? new Failure("space") : error
  }
}

// ---- Keeping ----

export async function keep(user, { id: book, title, author, format }, { auto = false } = {}) {
  await revise("copies", [ user, book ], record => ({ user, book, title, author, format, auto, copy: null, ...record, job: { done: 0, total: 0 } }))
  announce({ type: "copies" })
}

const progress = async ({ user, book }, job) => {
  const record = await revise("copies", [ user, book ], current => current && { ...current, job: { ...current.job, ...job } })
  if (!record) throw new Removed()
  announce({ type: "copies" })
}

// Downloads whatever is asked for, one book after the other. Returns "offline" when the network stopped it.
export function work() {
  return exclusively("copies", async () => {
    const tried = new Set()
    for (;;) {
      const user = await currentUser()
      const record = user && (await copiesOf(user)).find(({ book, job }) => job && !job.error && !tried.has(book))
      if (!record) return
      tried.add(record.book)
      if (await download(record) === "offline") return "offline"
    }
  })
}

async function download(record, attempts = 3) {
  const { user, book } = record
  let name
  try {
    const { books: [ info ], ...server } = await session([ book ])
    if (server.user_id !== user) throw new Stop("signed-out")
    if (!info) throw new Failure("gone")

    name = cacheName(user, book, info.version)
    const cache = await caches.open(name)
    // The former copy opens until the new one is complete.
    await deleteCaches(cacheName(user, book, ""), name, cacheName(user, book, record.copy))
    const bytes = info.format === "cbz" || info.format === "cbr" ? await downloadPages(record, info, cache) : await downloadFile(record, info, cache)
    await keepPages(user, info, cache, server)
    await keepShell(server.stamp)

    const [ after ] = (await session([ book ])).books
    if (after?.version !== info.version) {
      if (attempts > 1) return download(record, attempts - 1)
      throw new Failure("server")
    }
    if (!await caches.has(name)) throw new Failure("evicted")
    const kept = await revise("copies", [ user, book ], current => current && {
      ...current, title: info.title, author: info.author, format: info.format,
      copy: info.version, stamp: info.stamp, cover: Boolean(info.cover), bytes, keptAt: Date.now(), gone: false, outdated: false, job: null
    })
    if (!kept) throw new Removed()
    await deleteCaches(cacheName(user, book, ""), name)
    if (info.progress) await learnPosition(user, book, info.progress)
    announce({ type: "copies" })
  } catch (error) {
    if (error instanceof Removed) return deleteCaches(cacheName(user, book, ""))
    // Without network the pieces stay and the download goes on later.
    if (error instanceof Stop) return progress(record, { waiting: error.state }).then(() => error.state, () => {})
    if (!(error instanceof Failure)) console.error(error)
    if (name && name !== cacheName(user, book, record.copy)) await caches.delete(name)
    await progress(record, { done: 0, error: error instanceof Failure ? error.message : "server" }).catch(() => {})
  }
}

async function checkSpace(bytes) {
  const { quota, usage } = await navigator.storage?.estimate?.() ?? {}
  if (quota && bytes > quota - usage) throw new Failure("space")
}

async function downloadFile(record, info, cache) {
  const total = info.size
  const parts = Array.from({ length: Math.ceil(total / CHUNK) }, (_, index) => index)
  const missing = []
  for (const index of parts) if (!await cache.match(chunkKey(info.id, index))) missing.push(index)
  await checkSpace(missing.length * CHUNK > total ? total : missing.length * CHUNK)

  let done = total - missing.reduce((sum, index) => sum + Math.min(CHUNK, total - index * CHUNK), 0)
  await progress(record, { done, total, unit: "bytes", waiting: null })
  for (const index of missing) {
    const start = index * CHUNK
    const end = Math.min(start + CHUNK, total) - 1
    const response = await get(`/books/${info.id}/file`, { headers: { Range: `bytes=${start}-${end}` } })
    const bytes = await response.arrayBuffer().catch(() => { throw new Stop("offline") })
    // The file changed under the download, or something on the way ignores ranges.
    if (response.status !== 206 || bytes.byteLength !== end - start + 1) throw new Failure("server")
    await put(cache, chunkKey(info.id, index), new Response(bytes, { headers: { "Content-Type": response.headers.get("Content-Type") ?? "" } }))
    done += bytes.byteLength
    await progress(record, { done, total, waiting: null })
  }
  return total
}

async function downloadPages(record, info, cache) {
  await checkSpace(info.size)
  const list = `/books/${info.id}/pages`
  const { pages } = await (await get(list, { headers: { Accept: "application/json" } })).json()
  let done = 0
  let bytes = 0
  await progress(record, { done, total: pages.length, unit: "pages", waiting: null })
  const queue = [ ...pages ]
  const worker = async () => {
    for (let page = queue.shift(); page; page = queue.shift()) {
      let blob = await (await cache.match(page.url))?.blob()
      if (!blob) {
        const response = await get(page.url)
        blob = await response.blob().catch(() => { throw new Stop("offline") })
        await put(cache, page.url, new Response(blob, { headers: { "Content-Type": response.headers.get("Content-Type") ?? "" } }))
      }
      done++
      bytes += blob.size
      await progress(record, { done, total: pages.length, waiting: null })
    }
  }
  // Every worker settles before a failure is reported: none of them writes to the cache after it was deleted.
  const results = await Promise.allSettled(Array.from({ length: COMIC_PAGES_AT_ONCE }, worker))
  const failed = results.find(({ status }) => status === "rejected")
  if (failed) throw failed.reason
  return bytes
}

// ---- Pages: the reader page of a kept book, what it loads next to it, and the page shown without network ----

const assetsIn = text => new Set(text.match(/\/assets\/[^"'\s)?#&;]+/g) ?? [])

// Stylesheets name fonts. Scripts and fonts name nothing more.
async function keepAssets(html, extra = []) {
  const cache = await caches.open(PAGES)
  const wanted = assetsIn(html)
  for (const path of wanted) {
    if (!await cache.match(path)) await put(cache, path, await get(path, { cache: "default" }))
    if (path.endsWith(".css")) assetsIn(await (await cache.match(path)).text()).forEach(found => wanted.add(found))
  }
  for (const path of extra) if (!await cache.match(path)) await put(cache, path, await get(path, { cache: "default" }))
}

async function keepPages(user, info, cache, { pdf_files: pdfFiles }) {
  const own = `/books/${info.id}`
  // What was sent before now is in the pages fetched below, and no longer has to be drawn over them.
  const sent = (await changesOf(user)).filter(change => change.book === info.id && change.sent)
  const page = await get(`${own}/reader?keep=1`, { headers: { Accept: "text/html" } })
  const html = await page.clone().text()
  await keepAssets(html, info.format === "pdf" ? pdfFiles : [])
  if (info.cover) await get(info.cover, { redirect: "follow" }).then(cover => put(cache, `${own}/kept_cover`, cover), error => { if (error instanceof Stop) throw error })
  if (info.format === "cbz" || info.format === "cbr") {
    await put(cache, `${own}/pages`, await get(`${own}/pages`, { headers: { Accept: "application/json" } }))
  } else if (info.format !== "pdf") {
    await put(cache, `${own}/annotations`, await get(`${own}/annotations`, { headers: { Accept: "application/json" } }))
    await put(cache, `${own}/annotations?panel=1`, await get(`${own}/annotations?panel=1`, { headers: { Accept: "text/html" } }))
  }
  // Last: the page only changes once everything it needs is here.
  await put(cache, `${own}/reader`, page)
  for (const { id } of sent) await forgetChange(id)
}

async function keepShell(stamp) {
  const cache = await caches.open(PAGES)
  if (await getMeta("shellStamp") === stamp && await cache.match(SHELL)) return
  const page = await get(SHELL, { headers: { Accept: "text/html" } })
  await keepAssets(await page.clone().text())
  await put(cache, SHELL, page)
  await setMeta("shellStamp", stamp)
}

// ---- Refreshing ----

// Brings the kept books up to date with the server: last position, pages, new version of a file.
export function refresh() {
  return exclusively("refresh", async () => {
    const user = await currentUser()
    if (!user) return
    const copies = (await copiesOf(user)).filter(({ copy }) => copy)
    if (!copies.length) return
    const { books, ...server } = await session(copies.map(({ book }) => book))
    if (server.user_id !== user) throw new Stop("signed-out")

    await keepShell(server.stamp)
    for (const { book, copy, stamp } of copies) {
      const info = books.find(({ id }) => id === book)
      const set = values => revise("copies", [ user, book ], current => current && { ...current, ...values })
      if (!info) {
        await set({ gone: true })
        continue
      }
      if (info.progress) await learnPosition(user, book, info.progress)
      if (info.version !== copy) {
        await set({ gone: false, outdated: true, ...(!metered() && { job: { done: 0, total: 0 } }) })
      } else {
        const cache = await caches.open(cacheName(user, book, copy))
        const sent = (await changesOf(user)).some(change => change.book === book && change.sent)
        if (info.stamp !== stamp || sent) await keepPages(user, info, cache, server)
        await set({ gone: false, outdated: false, stamp: info.stamp, cover: Boolean(info.cover), title: info.title, author: info.author })
      }
    }
    await prune(user)
    // Signed out meanwhile: nothing written above may stay.
    if (await currentUser() !== user) await reconcile(null)
    announce({ type: "copies" })
  })
}

// Assets of former versions of the app that no kept page uses any more.
async function prune(user) {
  const cache = await caches.open(PAGES)
  const pages = [ await cache.match(SHELL) ]
  for (const { book, copy } of await copiesOf(user)) if (copy) pages.push(await caches.match(`/books/${book}/reader`, { cacheName: cacheName(user, book, copy), ignoreVary: true }))
  const used = new Set()
  for (const page of pages) if (page) assetsIn(await page.text()).forEach(path => used.add(path))
  for (const path of used) if (path.endsWith(".css")) assetsIn(await (await cache.match(path))?.text() ?? "").forEach(found => used.add(found))
  for (const { url } of await cache.keys()) {
    const { pathname } = new URL(url)
    if (pathname.startsWith("/assets/") && !used.has(pathname)) await cache.delete(url)
  }
}

// A browser short of space removes caches without a word, and a worker can stop between a cache and its record.
export async function reconcile(user) {
  const names = await caches.keys()
  const copies = user ? await copiesOf(user) : []
  const known = copies.map(({ book }) => cacheName(user, book, ""))
  await Promise.all(names.filter(name => name.startsWith("snugread-book-") && !known.some(prefix => name.startsWith(prefix))).map(name => caches.delete(name)))
  for (const { book, copy } of copies) {
    if (copy && !names.includes(cacheName(user, book, copy))) await revise("copies", [ user, book ], current => current && { ...current, copy: null, job: { done: 0, total: 0, error: "evicted" } })
  }
}

// ---- Next volume ----

const ALMOST_READ = 0.8

// Keeps the next volume of the series of each book read to 80% on this device, when the reader asked for it.
export async function keepNextVolumes() {
  const user = await currentUser()
  if (!user || !await getMeta("keepNext") || metered()) return
  const almostRead = (await positionsOf(user)).filter(({ percentage, followed }) => percentage >= ALMOST_READ && !followed)
  if (!almostRead.length) return

  const { books } = await session(almostRead.map(({ book }) => book))
  const next = books.filter(info => info.next)
  for (const { next: volume } of next) if (!await copyOf(user, volume.id)) await keep(user, volume, { auto: true })
  for (const { book } of almostRead) await revise("positions", [ user, book ], record => record && { ...record, followed: true })
}
