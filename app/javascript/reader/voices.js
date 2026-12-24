// Which voices of the browser can read a language, best first. A voice with localService false sends the text to its
// maker: it is offered, never chosen for the reader.

// macOS lists its joke voices, then its robotic ones, among the others.
const JOKES = /^(Albert|Bad News|Bahh|Bells|Boing|Bubbles|Cellos|Fred|Good News|Jester|Junior|Kathy|Organ|Ralph|Superstar|Trinoids|Whisper|Wobble|Zarvox)\b/
const ROBOTS = /^(Eddy|Flo|Grandma|Grandpa|Reed|Rocko|Sandy|Shelley|Jacques)\b/

const tagOf = lang => String(lang ?? "").replaceAll("_", "-").toLowerCase()
// Bokmål and Nynorsk books, Norwegian voices.
export const languageOf = lang => tagOf(lang).split("-")[0].replace(/^n[bn]$/, "no")

const regionOf = lang => {
  try { return new Intl.Locale(tagOf(lang)).region } catch { return undefined }
}

// The region the book names, else the reader's own, else the usual one: "fr" is Canadian in Quebec.
const wantedRegion = lang => {
  const own = navigator.languages.find(tag => languageOf(tag) === languageOf(lang) && regionOf(tag))
  try { return regionOf(lang) ?? regionOf(own) ?? new Intl.Locale(tagOf(lang)).maximize().region } catch { return undefined }
}

const score = (voice, region) => (JOKES.test(voice.name) ? -8 : 0) + (ROBOTS.test(voice.name) ? -6 : 0) +
  (regionOf(voice.lang) === region ? 4 : 0) + (voice.default ? 2 : 0) + (/premium|enhanced/i.test(voice.name) ? 3 : 0)

export const voicesFor = lang => {
  const region = wantedRegion(lang)
  return speechSynthesis.getVoices().filter(voice => languageOf(voice.lang) === languageOf(lang))
    .sort((a, b) => score(b, region) - score(a, region))
}

// The voice the reader chose for this language, else the best one of the device.
export const voiceFor = (lang, chosen) => {
  const voices = voicesFor(lang)
  return voices.find(voice => voice.voiceURI === chosen) ?? voices.find(voice => voice.localService) ?? null
}

// Most browsers load the list after the page, some never say when it is there.
export const voicesReady = async () => {
  for (let tries = 0; tries < 20 && !speechSynthesis.getVoices().length; tries++) await new Promise(resolve => setTimeout(resolve, 100))
}
