const SVG = "http://www.w3.org/2000/svg"

// One rectangle per line: a range gives one per piece of text, and one more for each element inside.
const lines = rects => {
  const found = []
  for (const { left, top, right, bottom } of rects) {
    if (right <= left) continue
    const line = found.find(line => Math.min(line.bottom, bottom) - Math.max(line.top, top) > (bottom - top) / 2 &&
      left - line.right < 48 && line.left - right < 48)
    if (!line) found.push({ left, top, right, bottom })
    else Object.assign(line, { left: Math.min(line.left, left), top: Math.min(line.top, top), right: Math.max(line.right, right), bottom: Math.max(line.bottom, bottom) })
  }
  return found
}

const shape = (name, attributes) => {
  const element = document.createElementNS(SVG, name)
  Object.entries(attributes).forEach(([ key, value ]) => element.setAttribute(key, value))
  return element
}

// The sentence being read: a light wash of the accent and a dashed line. The user's highlights have a solid line.
// ponytail: horizontal writing, like them; vertical text gets the same lines.
export const drawBand = rects => {
  const group = shape("g", { "data-sentence": "" })
  for (const { left, top, right, bottom } of lines(rects)) {
    const wash = shape("rect", { x: left - 2, y: top, width: right - left + 4, height: bottom - top, rx: 4 })
    wash.style.cssText = "fill: var(--accent); fill-opacity: 0.14"
    const line = shape("line", { x1: left, x2: right, y1: bottom, y2: bottom, "stroke-width": 2, "stroke-dasharray": "6 4" })
    line.style.stroke = "var(--accent)"
    group.append(wash, line)
  }
  return group
}
