// Headphones, media keys and the lock screen. Browsers only show them for a media element that plays, and a voice
// is none: a silent sound, made here, plays along. Chrome ignores one shorter than 5 seconds.
const SECONDS = 10
const RATE = 8000

const silence = () => {
  const size = SECONDS * RATE
  const header = new DataView(new ArrayBuffer(44))
  const text = (at, value) => [ ...value ].forEach((letter, index) => header.setUint8(at + index, letter.charCodeAt(0)))
  text(0, "RIFF"); header.setUint32(4, 36 + size, true); text(8, "WAVEfmt ")
  header.setUint32(16, 16, true); header.setUint16(20, 1, true); header.setUint16(22, 1, true)
  header.setUint32(24, RATE, true); header.setUint32(28, RATE, true); header.setUint16(32, 1, true); header.setUint16(34, 8, true)
  text(36, "data"); header.setUint32(40, size, true)
  // 8-bit samples are unsigned: 128 is silence.
  const audio = new Audio(URL.createObjectURL(new Blob([ header, new Uint8Array(size).fill(128) ], { type: "audio/wav" })))
  audio.loop = true
  return audio
}

export class MediaKeys {
  // handlers: the actions of the Media Session API. audio: what plays; without one, a silent sound stands for the voice.
  constructor(handlers, audio) {
    this.handlers = handlers
    this.audio = audio
  }

  play(metadata) {
    if (!("mediaSession" in navigator)) return
    this.audio ??= silence()
    this.audio.play().catch(() => {}) // Refused outside a click: the keys then stay with the system.
    navigator.mediaSession.metadata = new MediaMetadata(metadata)
    this.handle(this.handlers)
    navigator.mediaSession.playbackState = "playing"
  }

  pause() {
    if (!this.audio) return
    this.audio.pause()
    navigator.mediaSession.playbackState = "paused"
  }

  stop() {
    if (!this.audio) return
    this.pause()
    this.handle({})
    navigator.mediaSession.metadata = null
    navigator.mediaSession.playbackState = "none"
  }

  handle(handlers) {
    for (const action of Object.keys(this.handlers)) {
      try { navigator.mediaSession.setActionHandler(action, handlers[action] ?? null) } catch { /* unknown to this browser */ }
    }
  }
}
