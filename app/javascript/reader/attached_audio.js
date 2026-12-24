import { Letters } from "./letters"
import { Timeline } from "./timeline"

// Further than this from a sentence whose time is known, the place is an estimate and the page says so.
const NEAR = 30

const between = (points, value, from, to) => {
  const after = points.findIndex(point => point[from] > value)
  if (after === -1) return points.at(-1)[to]
  if (after === 0) return points[0][to]
  const [ low, high ] = [ points[after - 1], points[after] ]
  return low[to] + (high[to] - low[to]) * (value - low[from]) / (high[from] - low[from])
}

// An audiobook attached to the book (Audiobook on the server): its audio, and where each moment is in the text. Known for
// the sentences that were matched, worked out from the chapters for the rest.
export class AttachedAudio {
  static async load(url, view) {
    const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
    if (!response.ok) throw new Error(`audiobook: ${response.status}`)
    const data = await response.json()
    return data.status === "ready" && data.places.length ? new AttachedAudio(data, view) : null
  }

  constructor({ tracks, chapters, places, sentences }, view) {
    this.timeline = new Timeline(tracks.map(({ url, duration }) => ({ begin: 0, duration, url: () => url })))
    this.chapters = chapters
    this.sentences = sentences
    this.points = [ ...places, ...sentences ].sort(([ a ], [ b ]) => a - b)
    this.fractions = view.getSectionFractions()
  }

  // What is read at a time: { index, exact, key, span }. span(doc) gives letters of the section: those to mark, if known, and
  // the one that is being read (rounded: a hair before the first letter of a page would be the page before).
  at(time) {
    const found = this.sentences.findLast(([ start ]) => start <= time)
    const exact = Boolean(found) && time - found[0] < NEAR
    const place = between(this.points, time, 0, 1)
    const marked = exact && place < found[2] ? found : null
    const index = this.sectionAt(marked ? marked[1] : place)
    return {
      index, exact, key: marked?.[0],
      span: doc => {
        const letter = share => (share - this.fractions[index]) / (this.fractions[index + 1] - this.fractions[index]) * Letters.of(doc).total
        return { from: marked && Math.round(letter(marked[1])), to: marked && Math.round(letter(marked[2])), now: Math.round(letter(place)) }
      }
    }
  }

  // The moment that reads the page on screen: its first full sentence, else an estimate. null after the last words read aloud.
  timeOf(view) {
    const { index, doc } = view.renderer.getContents()[0]
    const letters = Letters.of(doc)
    const [ top, bottom ] = letters.of(view.lastLocation.range)
      .map(letter => this.fractions[index] + (this.fractions[index + 1] - this.fractions[index]) * letter / (letters.total || 1))
    const sentence = this.sentences.find(([ , start ]) => start >= top - 1e-7)
    if (sentence && sentence[1] < bottom) return sentence[0]
    return top >= this.points.at(-1)[1] ? null : between(this.points, top, 1, 0)
  }

  sectionAt(place) {
    const index = this.fractions.findIndex(fraction => fraction > place + 1e-9) - 1
    return index < 0 ? this.fractions.length - 2 : index
  }
}
