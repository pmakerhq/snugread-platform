// Sends what was read, highlighted and bookmarked. Everything is written here first, then sent: a lost connection, a closed
// tab or an expired session only delays it. Shared by the reader pages and the service worker.
import { announce, changesOf, copyOf, currentUser, db, exclusively, learnTime, now, positionsOf, revise } from "./store"

const TIMEOUT = 15000
const MINUTE = 60000
const MAX_TRAIL = 400
const EPOCH = "1970-01-01T00:00:00.000Z"
const UNREACHABLE = [ 429, 502, 503, 504 ]
const NO_BOOK = 404
const INVALID = 422

// Why a request did not go through: the network, or who is signed in.
class Stop extends Error {
  constructor(state) {
    super(state)
    this.state = state
  }
}

const iso = time => new Date(time).toISOString()

async function request(path, { method = "GET", body, user, token } = {}) {
  const headers = { Accept: "application/json", ...(body && { "Content-Type": "application/json" }), ...(token && { "X-CSRF-Token": token }), ...(user && { "X-SnugRead-User": user }) }
  // A redirect is the sign-in page: the session has expired.
  const response = await fetch(path, { method, headers, body: body && JSON.stringify(body), credentials: "same-origin", redirect: "manual", cache: "no-store", signal: AbortSignal.timeout(TIMEOUT) })
    .catch(() => { throw new Stop("offline") })
  if (UNREACHABLE.includes(response.status)) throw new Stop("offline")
  if (response.type === "opaqueredirect" || response.status === 401) throw new Stop("signed-out")
  return response
}

// Who is signed in, a token to write with, and what the server has for these books. Throws a Stop.
export async function session(ids = []) {
  const response = await request(`/kept_books.json?ids=${ids.join()}`)
  if (!response.ok) throw new Stop("offline")
  const data = await response.json()
  await learnTime(data.server_time)
  return data
}

// ---- Positions ----

export const samePlace = (one, other) => {
  const [ a, b ] = [ one.locator.locations ?? {}, other.locator.locations ?? {} ]
  if (a.cfi && a.cfi === b.cfi) return true
  // PDFs and comics are read by page.
  if (!a.cfi && !b.cfi && a.position && b.position) return a.position === b.position
  return Math.abs(one.percentage - other.percentage) < 0.005
}

// One entry a minute is enough to know how long the reading lasted. An entry that may have reached the server stays as it
// is: it is how the server recognizes a trail sent twice.
export function recordPosition(user, book, { locator, percentage, at }) {
  return revise("positions", [ user, book ], record => {
    const trail = [ ...record?.trail ?? [] ]
    const last = trail.at(-1)
    if (last && last.at > (record.attempted ?? 0) && Math.floor(last.at / MINUTE) === Math.floor(at / MINUTE)) trail.pop()
    trail.push({ percentage, position: locator.locations?.position, at: Math.max(at, (trail.at(-1)?.at ?? 0) + 1) })
    return { ...record, user, book, locator, percentage, trail, at: trail.at(-1).at, device: null, refused: null }
  })
}

// The position the server gave with a page or a check. It only replaces an older one that has nothing left to send.
export function learnPosition(user, book, { locator, percentage, read_at: readAt, device_name: device }) {
  return revise("positions", [ user, book ], record => {
    if (record?.trail.length) return
    const at = Date.parse(readAt)
    if (Date.parse(record?.knownAt) >= at) return
    return record?.at > at ? { ...record, knownAt: readAt } : { ...record, user, book, locator, percentage, at, device, knownAt: readAt, trail: [] }
  })
}

export function positionBody({ locator, percentage, knownAt, trail }) {
  const steps = trail.slice(0, MAX_TRAIL)
  const last = steps.at(-1)
  const whole = steps.length === trail.length
  return {
    // Part of a very long trail: a place good enough until the next request brings the last one.
    locator: whole ? locator : { locations: { totalProgression: last.percentage, ...(last.position && { position: last.position }) } },
    percentage: last.percentage, read_at: iso(last.at), known_at: knownAt ?? EPOCH,
    trail: steps.slice(0, -1).map(step => ({ percentage: step.percentage, position: step.position, read_at: iso(step.at) }))
  }
}

export const progressPath = book => `/books/${book}/progress`

// False when the server did not take it.
async function sendPosition(record, credentials) {
  const { user, book } = record
  while (record.trail.length) {
    const body = positionBody(record)
    const sent = Date.parse(body.read_at)
    await revise("positions", [ user, book ], current => current && { ...current, attempted: sent })
    const response = await write(progressPath(book), { method: "PUT", body, ...credentials })
    if (!response.ok) {
      if ([ NO_BOOK, INVALID ].includes(response.status)) await revise("positions", [ user, book ], current => current && { ...current, refused: response.status })
      return false
    }
    const { read_at: knownAt, other } = await response.json()
    record = await revise("positions", [ user, book ], current => {
      if (!current) return
      const conflict = other && !samePlace(other, record) ? { other, mine: { locator: record.locator, percentage: record.percentage, at: record.at } } : current.conflict
      return { ...current, knownAt, conflict, refused: null, trail: current.trail.filter(({ at }) => at > sent) }
    })
    if (!record) return true
    if (other) announce({ type: "conflict", book })
  }
  return true
}

export const settleConflict = (user, book) => revise("positions", [ user, book ], record => record && { ...record, conflict: null })

// ---- Highlights and bookmarks ----

// Plain HTTP has no crypto.randomUUID.
export const uuid = () => "10000000-1000-4000-8000-100000000000".replace(/[018]/g, digit =>
  (digit ^ crypto.getRandomValues(new Uint8Array(1))[0] & 15 >> digit / 4).toString(16))

// Stores a change to send. A highlight deleted before it was ever sent leaves nothing behind.
export async function recordChange(change) {
  if (change.method === "DELETE" && await cancelled(change)) return null
  return (await db()).add("changes", { ...change, at: now(), sent: false, attempts: 0 })
}

async function cancelled({ user, ref }) {
  const own = (await changesOf(user)).filter(change => change.ref === ref && !change.sent)
  if (!own.some(({ method }) => method === "POST") || own.some(({ attempts }) => attempts)) return false
  const transaction = (await db()).transaction("changes", "readwrite")
  own.forEach(({ id }) => transaction.store.delete(id))
  await transaction.done
  return true
}

export const forgetChange = async id => (await db()).delete("changes", id)

// The changes that a kept page or list does not show yet, sent or not.
export const changesFor = async (user, book, kind) => (await changesOf(user)).filter(change => change.book === book && change.kind === kind && !change.refused)

async function sendChange(change, credentials, results) {
  await revise("changes", change.id, current => current && { ...current, attempts: current.attempts + 1 })
  const body = change.method === "POST" ? { ...change.body, uuid: change.ref, created_at: iso(change.at) } : change.body
  const response = await write(change.path, { method: change.method, body, ...credentials })
  // Changing or deleting what is already deleted: nothing left to do.
  const done = response.ok || (response.status === 404 && change.method !== "POST")
  if (done) {
    results.set(change.id, response.ok && response.status !== 204 ? await response.json().catch(() => ({})) : {})
    const kept = await copyOf(change.user, change.book)
    // The kept page is older than this change: it stays to be shown over it until the page is kept again.
    if (kept) await revise("changes", change.id, current => current && { ...current, sent: true })
    else await forgetChange(change.id)
  } else if (response.status < 500) {
    await revise("changes", change.id, current => current && { ...current, refused: response.status })
  }
  return done
}

// ---- Sending ----

// The token of a page can be older than the session: a refusal is checked once with a new one.
async function write(path, options) {
  const response = await request(path, options)
  if (response.status !== INVALID || options.fresh?.done) return response
  const { user_id: user, csrf_token: token } = await session()
  if (user !== options.user) throw new Stop("signed-out")
  Object.assign(options.fresh, { done: true, token })
  return request(path, { ...options, token })
}

// Sends everything that waits, in order. Without a token (service worker, page opened offline) it asks who is signed in
// first: nothing is ever sent in the name of someone else. Returns the answers to the changes and a state: "sent", "offline",
// "signed-out", or "refused" when the server answered but did not take everything.
export function flush({ user, token } = {}) {
  return exclusively("outbox", async () => {
    const results = new Map()
    let state = "sent"
    try {
      user ??= await currentUser()
      const changes = user ? (await changesOf(user)).filter(({ sent, refused }) => !sent && refused !== INVALID) : []
      const waiting = user ? (await positionsOf(user)).filter(({ trail }) => trail.length) : []
      const positions = waiting.filter(({ refused }) => refused !== INVALID)
      if (positions.length < waiting.length) state = "refused"
      if (changes.length + positions.length === 0) return { state, results }

      const fresh = { done: !token, token }
      if (!token) {
        const signedIn = await session()
        if (signedIn.user_id !== user) throw new Stop("signed-out")
        fresh.token = signedIn.csrf_token
      }
      const credentials = { user, fresh, get token() { return fresh.token } }
      for (const change of changes) if (!await sendChange(change, credentials, results)) state = "refused"
      for (const position of positions) if (!await sendPosition(position, credentials)) state = "refused"
    } catch (error) {
      if (!(error instanceof Stop)) throw error
      state = error.state
    }
    announce({ type: "outbox", state })
    return { state, results }
  })
}

// Sends a change the reader just made. "queued": it waits on this device. "refused": the server does not want it, and it is
// forgotten, since the page says so at once.
export async function submit(change, credentials) {
  let id
  try {
    id = await recordChange({ user: credentials.user, ...change })
  } catch (error) {
    // No IndexedDB (some private windows): sent now or never.
    console.error(error)
    return sendNow(change, credentials)
  }
  if (id === null) return { status: "sent", result: {} }

  const { results } = await flush(credentials)
  if (results.has(id)) return { status: "sent", result: results.get(id) }
  const left = await (await db()).get("changes", id)
  if (!left || left.sent) return { status: "sent", result: {} }
  if (!left.refused) return { status: "queued" }
  await forgetChange(id)
  return { status: "refused" }
}

async function sendNow({ method, path, body, ref }, credentials) {
  try {
    const response = await request(path, { method, body: method === "POST" ? { ...body, uuid: ref } : body, ...credentials })
    return response.ok ? { status: "sent", result: response.status === 204 ? {} : await response.json().catch(() => ({})) } : { status: "refused" }
  } catch {
    return { status: "refused" }
  }
}

export { Stop }
