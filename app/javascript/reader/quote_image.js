// Draws a passage as an image: its words, then the cover, title and author of the book, in the colors of the page.
// quote-image.js of foliate-js is not used: it draws HTML through an SVG, without the fonts of the page, and WebKit
// refuses to read such a canvas back.
const WIDTH = 1200
const SQUARE = 1200
const TALLEST = 1920
const MARGIN = 104
const TOP = 176
const FOOTER = 264
const SIZES = [ 88, 72, 60, 50, 42, 36 ]
const LEADING = 1.42
const COVER_HEIGHT = 144

const RTL = /^[^\p{L}]*[\p{Script=Arabic}\p{Script=Hebrew}\p{Script=Syriac}\p{Script=Thaana}]/u
const CLOSING = /^[\p{Pe}\p{Pf}\p{Po}]/u

const graphemes = text => Array.from(new Intl.Segmenter(undefined, { granularity: "grapheme" }).segment(text), ({ segment }) => segment)

// Lines no wider than `width`, at most `limit` of them (then the last one ends with "…"). Words are kept whole, except
// the ones no line can hold: Chinese and Japanese have no spaces.
const wrap = (context, text, width, limit) => {
  const lines = []
  const fits = line => context.measureText(line).width <= width
  for (const paragraph of text.split("\n")) {
    if (!paragraph) {
      lines.push("")
      continue
    }
    let line = ""
    for (const word of paragraph.split(" ")) {
      const next = line ? `${line} ${word}` : word
      if (fits(next)) {
        line = next
        continue
      }
      if (line) lines.push(line)
      line = ""
      if (fits(word)) line = word
      else for (const letter of graphemes(word)) {
        if (line && !fits(line + letter) && !CLOSING.test(letter)) {
          lines.push(line)
          line = ""
        }
        line += letter
        if (lines.length > limit) break
      }
      if (lines.length > limit) break
    }
    lines.push(line)
    if (lines.length > limit) break
  }
  if (lines.length <= limit) return { lines, cut: false }

  while (limit > 1 && !lines[limit - 1]) limit -= 1 // Not a "…" alone under a blank line.
  let last = lines[limit - 1]
  while (last && !fits(`${last}…`)) last = graphemes(last).slice(0, -1).join("")
  return { lines: [ ...lines.slice(0, limit - 1), `${last.trimEnd()}…` ], cut: true }
}

const load = src => new Promise(resolve => {
  const image = new Image()
  image.onload = () => resolve(image)
  image.onerror = () => resolve(null)
  image.src = src
})
const loadFirst = async sources => {
  for (const src of sources) {
    const image = await load(src)
    if (image) return image
  }
}

// colors: { paper, ink, muted, accent }; fonts: { display, sans }. Answers whether the passage had to be cut.
export async function drawQuote(canvas, { text, title, author, covers, colors, fonts }) {
  const context = canvas.getContext("2d")
  const [ image ] = await Promise.all([ loadFirst(covers), ...[ fonts.display, fonts.sans, `600 1em ${fonts.sans}` ]
    .map(font => document.fonts.load(font.startsWith("600") ? font : `1em ${font}`)) ])

  // The largest size that fits a square, else the smallest one on a taller image.
  const layout = (size, height) => {
    context.font = `${size}px ${fonts.display}`
    const limit = Math.floor((height - TOP - FOOTER) / (size * LEADING))
    return { size, ...wrap(context, text, WIDTH - 2 * MARGIN, limit) }
  }
  let page
  for (const size of SIZES) if (!(page = layout(size, SQUARE)).cut) break
  if (page.cut) page = layout(SIZES.at(-1), TALLEST)

  const line = page.size * LEADING
  const height = Math.max(SQUARE, Math.ceil(TOP + page.lines.length * line + FOOTER))
  canvas.width = WIDTH
  canvas.height = height

  const rtl = RTL.test(text)
  const start = rtl ? WIDTH - MARGIN : MARGIN
  context.fillStyle = colors.paper
  context.fillRect(0, 0, WIDTH, height)

  // A ribbon hangs over the first line, as in a book left open.
  const ribbon = rtl ? start - 44 : start
  context.fillStyle = colors.accent
  context.beginPath()
  for (const [ x, y ] of [ [ 0, 0 ], [ 44, 0 ], [ 44, 112 ], [ 22, 90 ], [ 0, 112 ] ]) context.lineTo(ribbon + x, y)
  context.fill()

  context.direction = rtl ? "rtl" : "ltr"
  context.textAlign = "start"
  context.textBaseline = "middle"
  context.fillStyle = colors.ink
  context.font = `${page.size}px ${fonts.display}`
  // Short passages stand in the middle of the square.
  const top = TOP + Math.max(0, (height - TOP - FOOTER - page.lines.length * line) / 2)
  page.lines.forEach((words, at) => context.fillText(words, start, top + (at + 0.5) * line))

  const bottom = height - MARGIN - COVER_HEIGHT / 2
  let x = start
  if (image) {
    const width = Math.min(COVER_HEIGHT * image.naturalWidth / image.naturalHeight, COVER_HEIGHT * 1.2)
    context.drawImage(image, rtl ? start - width : start, bottom - COVER_HEIGHT / 2, width, COVER_HEIGHT)
    x += (rtl ? -1 : 1) * (width + 32)
  }
  const room = rtl ? x - MARGIN : WIDTH - MARGIN - x
  const credit = (words, font, color, y) => {
    context.font = font
    context.fillStyle = color
    context.fillText(wrap(context, words, room, 1).lines[0], x, y)
  }
  credit(title, `600 34px ${fonts.sans}`, colors.ink, author ? bottom - 24 : bottom)
  if (author) credit(author, `34px ${fonts.sans}`, colors.muted, bottom + 26)
  return page.cut
}
