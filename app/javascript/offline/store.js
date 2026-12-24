// What the browser keeps for offline reading, in IndexedDB (docs/decisions/0006-offline-reading.md). Shared by the pages and
// the service worker. Every record carries the id of its user and is only read for that user.
//   meta       user (who uses this browser now), skew, keepNext, stamps
//   copies     one per kept book: { user, book, title, author, format, copy, stamp, bytes, keptAt, gone, auto, job }
//              `copy` names the cache of a complete copy; `job` is a download in progress: { done, total, error }
//   positions  one per book read here: { user, book, locator, percentage, at, device, knownAt, trail, attempted, conflict }
//              `trail` holds the positions the server has not confirmed, the current one last
//   changes    highlights and bookmarks to send, in order: { id, user, book, kind, ref, method, path, body, at, sent, refused }
import { openDB } from "idb"

let opening
let skew = 0

export function db() {
  opening ??= openDB("snugread", 1, {
    upgrade(database) {
      database.createObjectStore("meta")
      database.createObjectStore("copies", { keyPath: [ "user", "book" ] })
      database.createObjectStore("positions", { keyPath: [ "user", "book" ] })
      database.createObjectStore("changes", { keyPath: "id", autoIncrement: true })
    },
    terminated() { opening = null }
  }).then(async database => {
    skew = await database.get("meta", "skew") ?? 0
    return database
  })
  opening.catch(() => { opening = null })
  return opening
}

export const getMeta = async key => (await db()).get("meta", key)
export const setMeta = async (key, value) => (await db()).put("meta", value, key)
export const currentUser = () => getMeta("user")

// The time of the server, as well as this device knows it: positions are compared between devices.
export const now = () => Date.now() + skew
export function learnTime(serverTime) {
  const difference = Date.parse(serverTime) - Date.now()
  // Under five seconds it is the network, not the clock.
  skew = Math.abs(difference) < 5000 ? 0 : difference
  return setMeta("skew", skew)
}

const ofUser = user => IDBKeyRange.bound([ user ], [ user, [] ])
export const copyOf = async (user, book) => (await db()).get("copies", [ user, book ])
export const positionOf = async (user, book) => (await db()).get("positions", [ user, book ])
export const copiesOf = async user => (await db()).getAll("copies", ofUser(user))
export const positionsOf = async user => (await db()).getAll("positions", ofUser(user))
export const changesOf = async user => (await (await db()).getAll("changes")).filter(change => change.user === user)

// Reads and writes a record in one transaction, so that a page and the service worker never undo each other. The callback
// returns the new record, or nothing to leave it as it is.
export async function revise(store, key, callback) {
  const transaction = (await db()).transaction(store, "readwrite")
  const record = await transaction.store.get(key)
  const changed = callback(record)
  if (changed) await transaction.store.put(changed)
  await transaction.done
  return changed ?? record
}

// What waits for the server, for "3 changes to send".
export async function unsent(user) {
  const changes = (await changesOf(user)).filter(({ sent }) => !sent)
  const positions = (await positionsOf(user)).filter(({ trail }) => trail.length)
  return { count: changes.length + positions.length, refused: [ ...changes, ...positions ].filter(({ refused }) => refused).length, changes, positions }
}

// One at a time across tabs and the service worker. Without the Web Locks API (plain HTTP) there is no service worker either.
export const exclusively = (name, callback) => navigator.locks ? navigator.locks.request(`snugread-${name}`, callback) : callback()

// The cache of what is the same for every book: assets, offline.html, and the page opened when there is no network.
export const PAGES = "snugread-v2"
export const SHELL = "/kept_books?shell=1"

const CHANNEL = "snugread"
const sender = new BroadcastChannel(CHANNEL)
export const announce = message => sender.postMessage(message)
export function listen(callback) {
  const channel = new BroadcastChannel(CHANNEL)
  channel.onmessage = ({ data }) => callback(data)
  return () => channel.close()
}

export const cacheName = (user, book, version) => `snugread-book-${user}-${book}-${version}`
export async function deleteCaches(prefix, ...except) {
  if (!globalThis.caches) return
  const names = (await caches.keys()).filter(name => name.startsWith(prefix) && !except.includes(name))
  await Promise.all(names.map(name => caches.delete(name)))
}

async function deleteRecords(store, records) {
  const transaction = (await db()).transaction(store, "readwrite")
  records.forEach(record => transaction.store.delete(store === "changes" ? record.id : [ record.user, record.book ]))
  await transaction.done
}

export async function removeCopy(user, book) {
  await (await db()).delete("copies", [ user, book ])
  await deleteCaches(cacheName(user, book, ""))
  announce({ type: "copies" })
}

// A user is signed in on this page. Whatever another one kept is removed, except what they have not sent yet: it waits,
// invisible, for the day they sign in again.
export async function adopt(user) {
  const previous = await currentUser()
  if (previous === user) return
  if (previous) await forget(previous, { unsent: false })
  await setMeta("user", user)
}

export async function forget(user, { unsent: withUnsent = true } = {}) {
  await deleteRecords("copies", await copiesOf(user))
  await deleteRecords("positions", (await positionsOf(user)).filter(({ trail }) => withUnsent || !trail.length))
  await deleteRecords("changes", (await changesOf(user)).filter(({ sent }) => withUnsent || sent))
  await deleteCaches(`snugread-book-${user}-`)
  await globalThis.caches?.open(PAGES).then(cache => cache.delete(SHELL))
  for (const key of [ "user", "keepNext", "shellStamp" ]) await (await db()).delete("meta", key)
  announce({ type: "copies" })
}

export async function discardRefused(user) {
  const { changes, positions } = await unsent(user)
  await deleteRecords("changes", changes.filter(({ refused }) => refused))
  await deleteRecords("positions", positions.filter(({ refused }) => refused))
  announce({ type: "outbox" })
}
