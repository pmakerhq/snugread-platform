import { Controller } from "@hotwired/stimulus"

const WIDTH = 1200
const HEIGHT = 1800
const MARGIN = 96
const PLANK = 18
const SHELVES_TOP = 430
const MAX_COVER = 560
const FONTS = [ "400 260px 'Young Serif'", "400 34px 'Atkinson Hyperlegible Next'", "600 34px 'Atkinson Hyperlegible Next'" ]

// The poster of the year page, drawn in the browser with the words and covers of the page: the preview is the
// file. Nothing is sent anywhere; Download saves the picture on the reader's own device.
export default class extends Controller {
  static targets = [ "canvas", "download" ]
  static values = { year: String, title: String, lines: Array, more: String, covers: Array, filename: String }

  connect() {
    this.element.hidden = false
    this.scheme = matchMedia("(prefers-color-scheme: dark)")
    this.redraw = () => this.draw()
    this.scheme.addEventListener("change", this.redraw)
    this.draw()
  }

  disconnect() {
    this.scheme.removeEventListener("change", this.redraw)
  }

  async draw() {
    this.downloadTarget.disabled = true
    const [ images ] = await Promise.all([
      Promise.all(this.coversValue.map(({ src }) => loadImage(src))),
      Promise.allSettled(FONTS.map((font) => document.fonts.load(font)))
    ])
    if (!this.element.isConnected) return

    paint(this.canvasTarget, { year: this.yearValue, title: this.titleValue, lines: this.linesValue, more: this.moreValue,
                               covers: this.coversValue.map((cover, index) => ({ ...cover, image: images[index] })) })
    this.downloadTarget.disabled = false
  }

  download() {
    this.canvasTarget.toBlob((blob) => {
      const link = document.createElement("a")
      link.href = URL.createObjectURL(blob)
      link.download = this.filenameValue
      link.click()
      setTimeout(() => URL.revokeObjectURL(link.href), 10_000)
    }, "image/png")
  }
}

// A cover that cannot be loaded gets the generated one, as on the page.
function loadImage(src) {
  if (!src) return null

  const image = new Image()
  image.src = src
  return image.decode().then(() => image, () => null)
}

function paint(canvas, { year, title, lines, more, covers }) {
  const style = getComputedStyle(canvas)
  const color = (name) => style.getPropertyValue(`--${name}`).trim()
  const context = canvas.getContext("2d")
  const write = (text, x, y, font, fill) => {
    context.font = font
    context.fillStyle = fill
    context.fillText(text, x, y)
  }

  canvas.width = WIDTH
  canvas.height = HEIGHT
  context.fillStyle = color("paper")
  context.fillRect(0, 0, WIDTH, HEIGHT)
  ribbon(context, color("accent"))
  write(title, MARGIN, 140, "400 48px 'Young Serif', Georgia, serif", color("ink-muted"))
  write(year, MARGIN - 8, 364, "400 260px 'Young Serif', Georgia, serif", color("ink"))

  // The words stand on the bottom margin and the shelves take what is left above them.
  const [ first, ...others ] = lines
  const blocks = [ { text: first, font: "400 54px 'Young Serif', Georgia, serif", fill: color("ink"), leading: 68 } ]
    .concat(others.concat(more || []).map((text) => ({ text, font: "400 38px 'Atkinson Hyperlegible Next', sans-serif", fill: color("ink-muted"), leading: 50 })))
  blocks.forEach((block) => {
    context.font = block.font
    block.rows = balance(context, block.text, WIDTH - 2 * MARGIN, 2)
    block.height = block.rows.length * block.leading + 16
  })
  let y = HEIGHT - MARGIN - blocks.reduce((sum, { height }) => sum + height, 0)
  shelves(context, covers, y - 50, color)
  blocks.forEach(({ rows, font, fill, leading }) => {
    rows.forEach((row) => write(row, MARGIN, y += leading, font, fill))
    y += 16
  })
}

function ribbon(context, fill) {
  const [ left, right, bottom ] = [ WIDTH - MARGIN - 84, WIDTH - MARGIN, 250 ]
  context.fillStyle = fill
  context.beginPath()
  context.moveTo(left, 0)
  context.lineTo(right, 0)
  context.lineTo(right, bottom)
  context.lineTo((left + right) / 2, bottom - 42)
  context.lineTo(left, bottom)
  context.fill()
}

// Rows of covers standing on planks, as large as the space allows: one book fills it as well as forty.
function shelves(context, covers, bottom, color) {
  if (!covers.length) return

  const { columns, width } = fit(covers.length, bottom - SHELVES_TOP)
  const rows = Math.ceil(covers.length / columns)
  const [ height, gap ] = [ width * 1.5, gapFor(width) ]
  const step = (bottom - SHELVES_TOP) / rows

  for (let row = 0; row < rows; row++) {
    const books = covers.slice(row * columns, (row + 1) * columns)
    const floor = SHELVES_TOP + step * (row + 1) - PLANK
    const span = books.length * width + (books.length - 1) * gap
    // A full row fills the plank; the last one stands on the left of it, like books do. A lone row is centered.
    let x = rows === 1 ? (WIDTH - span) / 2 : MARGIN + (WIDTH - 2 * MARGIN - columns * width - (columns - 1) * gap) / 2
    context.fillStyle = color("shelf")
    roundedRect(context, MARGIN - 32, floor, WIDTH - 2 * MARGIN + 64, PLANK, 5)
    context.fill()
    books.forEach((book) => {
      drawCover(context, book, x, floor - height, width, height, color)
      x += width + gap
    })
  }
}

const gapFor = (width) => Math.max(10, width * 0.12)

function fit(count, areaHeight) {
  const areaWidth = WIDTH - 2 * MARGIN
  let best = { columns: 1, width: 0 }
  for (let columns = 1; columns <= count; columns++) {
    const rows = Math.ceil(count / columns)
    const byWidth = areaWidth / (columns + (columns - 1) * 0.12)
    const byHeight = (areaHeight / rows - PLANK) * 0.9 / 1.5
    const width = Math.min(byWidth, byHeight, MAX_COVER)
    if (width > best.width) best = { columns, width }
  }
  return best
}

function drawCover(context, { image, title, color: index }, x, y, width, height, color) {
  context.save()
  context.shadowColor = "rgba(0, 0, 0, 0.28)"
  context.shadowBlur = width * 0.08
  context.shadowOffsetY = width * 0.03
  context.fillStyle = color(`cover-${index}`)
  roundedRect(context, x, y, width, height, [ width * 0.02, width * 0.06, width * 0.06, width * 0.02 ])
  context.fill()
  context.restore()

  context.save()
  roundedRect(context, x, y, width, height, [ width * 0.02, width * 0.06, width * 0.06, width * 0.02 ])
  context.clip()
  if (image) {
    const scale = Math.max(width / image.naturalWidth, height / image.naturalHeight)
    const [ w, h ] = [ image.naturalWidth * scale, image.naturalHeight * scale ]
    context.drawImage(image, x + (width - w) / 2, y + (height - h) / 2, w, h)
  } else {
    const size = width * 0.12
    context.font = `400 ${size}px 'Young Serif', Georgia, serif`
    context.fillStyle = color("cover-ink")
    wrap(context, title, width * 0.74, 6).forEach((row, line) => context.fillText(row, x + width * 0.16, y + size * (1.9 + line * 1.2)))
  }
  // The stitched spine of .sr-book__cover.
  const thread = width / 95
  for (let stitch = 0; stitch < 2; stitch++) {
    context.fillStyle = "rgba(0, 0, 0, 0.22)"
    context.fillRect(x + stitch * thread * 7, y, thread * 2, height)
    context.fillStyle = "rgba(255, 255, 255, 0.10)"
    context.fillRect(x + stitch * thread * 7 + thread * 2, y, thread * 2, height)
  }
  context.restore()
}

function roundedRect(context, x, y, width, height, radii) {
  context.beginPath()
  context.roundRect(x, y, width, height, radii)
}

// The same number of lines, as even as they can be: no last word alone on its line.
function balance(context, text, width, limit) {
  let rows = wrap(context, text, width, limit)
  while (rows.length > 1) {
    const tighter = wrap(context, text, width -= 20, limit + 1)
    if (tighter.length > rows.length || rows.at(-1).endsWith("…")) break
    rows = tighter
  }
  return rows
}

// Lines of text that fit the width; the last one ends with an ellipsis when there is more.
function wrap(context, text, width, limit) {
  const rows = [ "" ]
  for (const word of text.split(" ")) {
    const row = `${rows.at(-1)} ${word}`.trim()
    if (rows.at(-1) === "" || context.measureText(row).width <= width) rows[rows.length - 1] = row
    else rows.push(word)
  }
  const kept = rows.slice(0, limit)
  if (rows.length > limit) kept[limit - 1] += "…"
  return kept.map((row) => {
    if (context.measureText(row).width <= width) return row
    while (row.length > 1 && context.measureText(`${row}…`).width > width) row = row.slice(0, -1).replace(/…$/, "")
    return `${row}…`
  })
}
