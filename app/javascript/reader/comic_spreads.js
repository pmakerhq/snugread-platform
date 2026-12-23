// Pairs the pages of a comic as the printed book does: the cover alone, then two by two in reading order. A wide page
// (a drawing over two pages) stays whole and pairing starts again after it. `standalone` lists the pages the reader
// asked to see alone, which shifts the pairs that follow on a badly cut scan.
export const isWide = page => page.width > page.height

export function spreads(pages, standalone) {
  const result = []
  let waiting = null
  for (const page of pages) {
    const alone = page.number === 1 || isWide(page) || standalone.includes(page.number)
    if (waiting && !alone) {
      result.push([ waiting, page.number ])
      waiting = null
      continue
    }
    if (waiting) result.push([ waiting ])
    waiting = alone ? null : page.number
    if (alone) result.push([ page.number ])
  }
  if (waiting) result.push([ waiting ])
  return result
}
