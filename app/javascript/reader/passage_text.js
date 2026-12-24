export const BLOCKS = "address, article, aside, blockquote, dd, div, dt, figcaption, figure, h1, h2, h3, h4, h5, h6, hr, li, p, pre, section, td, th, tr"
const LINE = "\u2028"
const PARAGRAPH = "\u2029"

// Text of a range as a reader would type it: a blank line between paragraphs, a new line where the book
// has one (verse), nothing left of the file's own line wrapping, no soft hyphens.
export function passageText(range) {
  const passage = range.cloneContents()
  passage.querySelectorAll("br").forEach(br => br.replaceWith(LINE))
  passage.querySelectorAll(BLOCKS).forEach(block => { block.before(PARAGRAPH); block.after(PARAGRAPH) })
  return passage.textContent
    .replace(/\u00AD/g, "")
    .replace(/[^\S\u2028\u2029]+/g, " ")
    .replace(/\s*\u2029\s*/g, "\n\n")
    .replace(/ ?\u2028 ?/g, "\n")
    .trim()
}
