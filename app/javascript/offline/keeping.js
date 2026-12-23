// Keeping and removing books from a page. The work itself is done by the service worker (copies.js).
import { tellWorker, userId } from "./page"
import { copiesOf, copyOf, listen, removeCopy, revise, announce } from "./store"

export async function keepBook(book) {
  // Asked on a click: some browsers only grant it, or show their question, then.
  navigator.storage?.persist?.().catch(() => {})
  await tellWorker({ type: "keep", user: userId(), book })
}

// Stops a download. An older complete copy stays.
export async function cancelBook(id) {
  if (!(await copyOf(userId(), id))?.copy) return removeCopy(userId(), id)
  await revise("copies", [ userId(), id ], record => record && { ...record, job: null })
  announce({ type: "copies" })
}

export const removeBook = id => removeCopy(userId(), id)

export const percentDone = ({ done, total }) => total ? Math.floor(done / total * 100) : 0

// One read of the store for all the cards of a page. Calls back now and at each change; returns how to stop.
const watchers = new Set()
let records
let stopListening

async function reload() {
  records = await copiesOf(userId())
  watchers.forEach(watcher => watcher(records))
}

export function watchCopies(callback) {
  watchers.add(callback)
  stopListening ??= listen(({ type }) => type === "copies" && reload().catch(console.error))
  if (records) callback(records)
  else if (watchers.size === 1) reload().catch(console.error)
  return () => watchers.delete(callback)
}
