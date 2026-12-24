// Whether the text was copied.
export async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text)
    return true
  } catch { // Not offered over plain HTTP, which many home servers use.
    return copyWithCommand(text)
  }
}

function copyWithCommand(text) {
  let written = false
  const fill = event => {
    event.preventDefault()
    event.clipboardData.setData("text/plain", text)
    written = true
  }
  document.addEventListener("copy", fill, { once: true })
  document.execCommand("copy")
  document.removeEventListener("copy", fill)
  return written
}
