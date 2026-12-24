// Chrome cuts an online voice after 15 seconds: no single utterance comes near.
const LONGEST = 200
const SILENCE = 5000

// Cut after a comma or a semicolon, else between two words. The pieces put together are the text.
export const pieces = text => {
  const found = []
  while (text.length > LONGEST) {
    const head = text.slice(0, LONGEST)
    const pause = Math.max(...[ ", ", "; ", ": ", "— " ].map(mark => head.lastIndexOf(mark)))
    const cut = pause > LONGEST / 3 ? pause + 2 : head.lastIndexOf(" ") + 1 || LONGEST
    found.push(text.slice(0, cut))
    text = text.slice(cut)
  }
  return [ ...found, text ]
}

// speechSynthesis without its traps. pause() and resume() do not work on Android and a paused voice is lost in
// Chrome after a while: stopping cancels, and the caller says the sentence again.
export class Speaker {
  // Resolves to "done", "stopped" (by stop or by another page) or "failed". Speaks before it returns: Safari only
  // allows it in the reader's own click.
  async say(text, { onWord, ...options }) {
    this.stop()
    let before = 0
    for (const piece of pieces(text)) {
      const start = before
      const outcome = await this.utter(piece, options, at => onWord?.(start + at))
      if (outcome !== "done") return outcome
      before += piece.length
    }
    return "done"
  }

  stop() {
    this.finish?.("stopped")
    if (speechSynthesis.speaking || speechSynthesis.pending) speechSynthesis.cancel()
  }

  utter(text, { voice, rate, volume }, onWord) {
    return new Promise(resolve => {
      // Kept on the object: Chrome forgets the events of an utterance nothing refers to.
      const utterance = this.utterance = Object.assign(new SpeechSynthesisUtterance(text), { voice, lang: voice.lang, rate, volume })
      let timer
      const finish = this.finish = outcome => {
        clearTimeout(timer)
        if (this.finish === finish) this.finish = null
        resolve(outcome)
      }
      const giveUp = outcome => {
        if (this.finish !== finish) return
        finish(outcome)
        speechSynthesis.cancel()
      }
      // Some engines stop without a word: go on after twice the time the slowest voice needs.
      const started = () => {
        clearTimeout(timer)
        timer = setTimeout(() => giveUp("done"), SILENCE + text.length * 250 / rate)
      }
      utterance.onstart = started
      utterance.onend = () => finish("done")
      utterance.onerror = ({ error }) => finish([ "canceled", "interrupted" ].includes(error) ? "stopped" : "failed")
      utterance.onboundary = ({ name, charIndex }) => { if (name !== "sentence") onWord(charIndex) }
      timer = setTimeout(() => speechSynthesis.speaking ? started() : giveUp("failed"), SILENCE)
      speechSynthesis.resume()
      speechSynthesis.speak(utterance)
    })
  }
}
