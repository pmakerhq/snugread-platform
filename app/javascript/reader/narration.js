import { Letters } from "./letters"
import { Timeline } from "./timeline"

const SMIL = "http://www.w3.org/ns/SMIL"
const UNITS = { h: 3600, min: 60, s: 1, ms: 0.001 }

// "1:02:03.5", "02:03", "3.5s", "120ms" or "7" as seconds.
const seconds = clock => {
  if (!clock) return null
  const [ , value, unit ] = clock.trim().match(/^([\d.]+)(h|min|s|ms)$/) ?? []
  return unit ? value * UNITS[unit] : clock.split(":").reduce((total, part) => total * 60 + Number(part), 0)
}

const resolve = (href, base) => decodeURI(new URL(href, new URL(encodeURI(base), "http://book/")).href.slice("http://book/".length))

// The narration that comes inside an EPUB (Media Overlays): which element of the page each piece of audio reads.
// The reading engine has a player for it, but one that only steps through elements: no time, no 15 seconds back, no
// chapters, and it marks the wrong page of a fixed layout. Its audio plays here like an attached audiobook.
export class Narration {
  static in(book) { return book.sections.some(({ mediaOverlay }) => mediaOverlay) }

  static async load(view) {
    const narration = new Narration(view)
    const { sections } = view.book
    const files = new Map()
    for (const section of sections) {
      if (section.mediaOverlay && !files.has(section.mediaOverlay)) files.set(section.mediaOverlay, await narration.read(section.mediaOverlay.href))
    }
    // One file may tell about several documents: in the order of the book.
    const read = [ ...files.values() ].flat()
    sections.forEach(({ id }, index) => narration.add(read.filter(({ path }) => path === id), index))
    if (!narration.marks.length) return null

    narration.open()
    return narration
  }

  constructor(view) {
    this.book = view.book
    this.view = view
    this.marks = []
    this.clips = []
  }

  async read(href) {
    const doc = new DOMParser().parseFromString(await (await this.book.loadBlob(href)).text(), "application/xml")
    return [ ...doc.getElementsByTagNameNS(SMIL, "par") ].flatMap(par => {
      const text = par.getElementsByTagNameNS(SMIL, "text")[0]?.getAttribute("src")
      const audio = par.getElementsByTagNameNS(SMIL, "audio")[0]
      const [ begin, end ] = [ seconds(audio?.getAttribute("clipBegin")) ?? 0, seconds(audio?.getAttribute("clipEnd")) ]
      if (!text || !audio?.getAttribute("src") || !(end > begin)) return []
      const [ path, id ] = resolve(text, href).split("#")
      return [ { path, id, src: resolve(audio.getAttribute("src"), href), begin, end } ]
    })
  }

  add(pars, index) {
    for (const { id, src, begin, end } of pars) {
      let clip = this.clips.at(-1)
      // The next words of the same file go on without a cut.
      if (clip?.src !== src || Math.abs(begin - clip.begin - clip.duration) > 0.5) {
        clip = { src, begin, duration: 0, start: clip ? clip.start + clip.duration : 0, url: () => this.address(src) }
        this.clips.push(clip)
      }
      clip.duration = end - clip.begin
      this.marks.push({ index, id, time: clip.start + begin - clip.begin, length: end - begin })
    }
  }

  open() {
    this.timeline = new Timeline(this.clips)
    this.urls = new Map()
    const entries = items => (items ?? []).flatMap(item => [ item, ...entries(item.subitems) ])
    this.chapters = entries(this.book.toc).flatMap(({ label, href }) => {
      const index = this.view.resolveNavigation(href)?.index
      const inside = this.marks.filter(mark => mark.index === index)
      const mark = inside.find(({ id }) => id && id === decodeURIComponent(href.split("#")[1] ?? "")) ?? inside[0]
      return mark ? [ { title: label?.trim(), start: mark.time } ] : []
    }).filter(({ start }, index, all) => index === 0 || start > all[index - 1].start)
  }

  async address(src) {
    if (!this.urls.has(src)) this.urls.set(src, URL.createObjectURL(await this.book.loadBlob(src)))
    return this.urls.get(src)
  }

  at(time) {
    const mark = this.marks.findLast(mark => mark.time <= time) ?? this.marks[0]
    return {
      index: mark.index, exact: true, key: mark.time, id: mark.id,
      span: doc => {
        const element = doc.getElementById(mark.id)
        if (!element) return null
        const range = doc.createRange()
        range.selectNodeContents(element)
        const [ from, to ] = Letters.of(doc).of(range)
        return { from, to, now: from + (to - from) * Math.min(0.99, (time - mark.time) / mark.length) }
      }
    }
  }

  timeOf({ renderer, lastLocation, isFixedLayout }) {
    const [ { index = renderer.index, doc } ] = renderer.getContents()
    const { range } = lastLocation
    const starts = ({ id }) => {
      const element = doc.getElementById(id)
      return element && range.comparePoint(element, 0) >= 0
    }
    return (this.marks.find(mark => mark.index === index && (isFixedLayout || starts(mark))) ?? this.marks.find(mark => mark.index > index))?.time ?? null
  }
}
