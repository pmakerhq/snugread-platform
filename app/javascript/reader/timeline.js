// Several audio files, or pieces of them, played as one: a time counts from the start of the first.
// clips: { begin, duration, url } where begin is a time of the file and url gives its address.
// Events: "tick" about four times a second, "ended", "error".
export class Timeline extends EventTarget {
  constructor(clips) {
    super()
    this.duration = 0
    this.clips = clips.map(clip => {
      const start = this.duration
      this.duration += clip.duration
      return { ...clip, start }
    })
    this.audio = new Audio()
    this.audio.preload = "metadata"
    this.audio.addEventListener("timeupdate", () => this.tick())
    this.audio.addEventListener("ended", () => this.next())
    this.audio.addEventListener("error", () => this.fail())
  }

  get time() { return this.clip ? this.clip.start + Math.max(0, this.audio.currentTime - this.clip.begin) : 0 }
  get playing() { return !this.audio.paused }

  set rate(rate) { this.audio.playbackRate = this.audio.defaultPlaybackRate = rate }
  set volume(volume) { this.audio.volume = volume }

  async seek(time) {
    const run = this.run = {}
    const clip = this.clips.findLast(({ start }) => start <= time) ?? this.clips[0]
    if (clip !== this.clip) {
      const url = await clip.url()
      if (this.run !== run) return
      if (url !== this.src) this.audio.src = this.src = url
      this.clip = clip
    }
    this.audio.currentTime = clip.begin + time - clip.start
  }

  async play() {
    if (this.audio.error) { // The network may be back.
      const { time } = this
      this.audio.load()
      this.audio.currentTime = this.clip.begin + time - this.clip.start
    }
    await this.audio.play()
  }

  pause() { this.audio.pause() }

  close() {
    this.run = null
    this.audio.pause()
    this.audio.removeAttribute("src")
    this.src = this.clip = null
  }

  tick() {
    if (!this.clip || this.audio.paused) return
    // A piece of a file ends before the file does.
    if (this.audio.currentTime >= this.clip.begin + this.clip.duration && this.clip !== this.clips.at(-1)) this.next()
    else this.dispatchEvent(new Event("tick"))
  }

  async next() {
    const clip = this.clips[this.clips.indexOf(this.clip) + 1]
    if (!clip) return this.dispatchEvent(new Event("ended"))
    try {
      await this.seek(clip.start)
      await this.audio.play()
    } catch (error) {
      if (error.name !== "AbortError") this.fail() // Paused meanwhile.
    }
  }

  fail() {
    if (this.src) this.dispatchEvent(new Event("error"))
  }
}
