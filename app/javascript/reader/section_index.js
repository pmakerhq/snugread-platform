// The section that a locator href names (docs/decisions/0001-web-reader.md, 4.1), null when unknown.
export const sectionIndex = async (book, href) => {
  const path = String(href).replace(/^\//, "")
  const index = book.sections.findIndex(({ id }, at) => (typeof id === "string" ? id : `section/${at}`) === path)
  if (index >= 0) return index
  // Percent-encoded path or fragment.
  try { return (await book.resolveHref(path))?.index ?? null } catch { return null }
}
