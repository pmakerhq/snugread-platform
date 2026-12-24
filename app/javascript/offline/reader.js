// Opens a reader page at the position this device knows best, before the reader starts.
import { isKept, start, userId } from "./page"
import { positionOf } from "./store"
import { learnPosition } from "./outbox"

const PATIENCE = 1500

const root = () => document.querySelector("[data-reading-progress-url-value]")
export const book = Number(root()?.dataset.readingProgressUrlValue.match(/\/books\/(\d+)\//)?.[1])

export async function prepare() {
  const ready = start()
  let late = false
  // Reading never waits for IndexedDB.
  await Promise.race([ ready.then(() => restore(() => late)).catch(console.error), new Promise(resolve => setTimeout(() => { late = true; resolve() }, PATIENCE)) ])
}

async function restore(isLate) {
  if (isKept()) document.getElementById("toasts")?.replaceChildren()
  const rendered = JSON.parse(document.querySelector("[data-offline-reading-progress-value]")?.dataset.offlineReadingProgressValue || "null")
  if (rendered) await learnPosition(userId(), book, rendered)
  const known = await positionOf(userId(), book)
  const { searchParams } = new URL(location)
  const asked = !isKept() && [ "bookmark", "highlight", "shared_note" ].some(name => searchParams.has(name))
  if (isLate() || !known || asked || !(known.at > Date.parse(rendered?.read_at ?? 0))) return

  // What the server knew is older: neither its position nor its "Continued from" holds.
  document.getElementById("toasts")?.replaceChildren()
  const element = root()
  const prefix = [ "reader", "reader-pdf", "reader-comic" ].find(name => element.hasAttribute(`data-${name}-resume-value`))
  element.setAttribute(`data-${prefix}-resume-value`, JSON.stringify(known.locator))
  element.setAttribute(`data-${prefix}-resume-percentage-value`, known.percentage)
}
