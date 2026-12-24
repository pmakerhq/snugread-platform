// The Web Speech API for the browser of the specs, which has no voices: `speech.spoken` is what was said, and a
// sentence lasts until `speech.end()`.
(() => {
  const voice = (name, lang, localService = true) => ({ name, lang, localService, voiceURI: name, default: false })
  const speech = window.speech = {
    voices: [ voice("Albert", "en-US"), voice("Cloud English", "en-US", false), voice("Samantha", "en-US"), voice("Thomas", "fr-FR"), voice("Nuage", "it-IT", false) ],
    spoken: [],
    current: null,
    end() { this.finish("onend", {}) },
    fail(error) { this.finish("onerror", { error }) },
    word(charIndex) { this.current.onboundary({ name: "word", charIndex }) },
    finish(handler, event) {
      const utterance = this.current
      this.current = null
      utterance?.[handler]?.(event)
    }
  }
  window.SpeechSynthesisUtterance = class { constructor(text) { this.text = text } }
  Object.defineProperty(window, "speechSynthesis", { configurable: true, value: {
    get speaking() { return speech.current !== null },
    pending: false,
    getVoices: () => speech.voices,
    addEventListener() {},
    removeEventListener() {},
    resume() {},
    cancel() { setTimeout(utterance => utterance?.onerror?.({ error: "canceled" }), 0, speech.current); speech.current = null },
    speak(utterance) {
      speech.current = utterance
      speech.spoken.push({ text: utterance.text, voice: utterance.voice.name, rate: utterance.rate, volume: utterance.volume })
      setTimeout(() => utterance.onstart?.({}))
    }
  } })
})()
