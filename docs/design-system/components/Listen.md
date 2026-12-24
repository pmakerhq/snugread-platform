# Listen and Sleep timer

The voice that reads the book, in the footer of the reader, and the timer that ends the evening. Issue #162.

## When to use

- Listen: EPUB, MOBI and AZW3 whose text flows. Removed from the toolbar and from Tools for a fixed-layout book, and in a browser that cannot speak. PDF and comics have no such text and never list it.
- Sleep timer: every reader. "End of chapter" is offered only where the book has contents to follow; PDF and comics offer minutes.

## ViewComponents

| Component | Renders |
| --- | --- |
| `Reader::ListenBarComponent` | Previous sentence, play or pause, next sentence, voice and speed, stop. Takes the left of the footer while listening. |
| `Reader::ListenOptionsComponent` | The `listen_options` BottomSheet: voice, speed, and why the device cannot read when it cannot. |
| `Reader::SleepComponent(chapters:)` | The `sleep_panel` BottomSheet, the dimming (`.sr-dim`) and the card shown when time is up (`.sr-rest`). |
| `Reader::SleepChipComponent` | Moon and time left, next to the position. Hidden without a timer, and in the comic reader on a phone, whose slider needs the room. |

Any element with `data-sleep-left` receives the time left ("12 min", "End of chapter").

## The voice

- The voice and the page are one place. The voice brings its page; a page turned by hand moves the voice there after a moment, or moves the place where it starts again when paused. The position and the reading time are saved as for silent reading.
- A search result or a note opened on its page (`held` in `reader:relocate`) is shown, not read: the voice pauses, and the timer sees no end of chapter. Play then reads from the page on screen.
- It starts at the first sentence that begins on the page. Pause, then play, says the whole sentence again: browsers do not resume reliably.
- Voices of the device come first. An online voice is never picked for the reader: they choose it, the sheet says that the text leaves the device, and the footer says "Online voice" as long as it reads.
- Speed and voice (one per language) are kept per user on the device, since each device has its own voices.
- Listening and the timer work on a book kept on the device, without network, with the voices of the device.
- Not read: notes and their marks, page numbers of the printed book, code, formulas, hidden text.
- A passage in another language gets a voice of that language when the device has one of its own, else the voice of the book.

## The sentence mark

A 14% `accent` wash with a dashed 2px `accent` line under the words, drawn over the page: the book is not changed. Highlights keep a solid line and their own color, so both can be seen on the same words, without color too.

## Time left in the chapter

"12 min left in chapter": the share of the book up to the next entry of the contents, at the reader's own pace (`ReadingPace`). Counted in the browser, so it needs no network. On a phone it replaces the chapter title of the footer, which the toolbar already shows, and leaves its place to "Camille left a note" ([ReadingTogether](ReadingTogether.md)); that line comes back after listening. Without contents it counts the book.

## Winding down

- Over the last five minutes the page dims, to 20% at most: muted text stays at 4.5:1 in light, dark and sepia. The voice lowers over the last minute.
- The voice ends its sentence, never stops in the middle. With "End of chapter" it stops before the first word of the next one.
- "Good place to stop" offers "Keep reading" ("Keep listening" when the voice was on) and "Bookmark this page". Turning the page keeps reading too. It sits above the "Back to 42%" pill when both are there.
- The end is a time of day: a device that slept past it shows the card when it wakes up.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Listening | The buttons come first; the chapter and the time left leave below 1024px, the percent on a phone | `data-listening` on the footer |
| Playing or paused | Icon and label of the button; the Listen button of the toolbar is pressed while it reads | `data-playing`, `aria-label`, `aria-pressed` |
| No voice, only online voices, voice that does not answer | The sheet opens with a warning banner that says which | `hidden` |
| Timer on | Chip in the footer, time in the row of Tools, "Turn off" in the panel | `hidden` |
| Time is up | Page dimmed, `.sr-rest` card at the bottom | `hidden` |

## Accessibility

- `L` plays and pauses, `Shift` with the left or right arrow moves by sentence, the media keys do the same. The labels change with the state, buttons are 44px.
- While the voice reads, the page announcements for screen readers are silent (`aria-live="off"`), so two voices never speak at once.
- The card does not take the focus: the arrow keys still turn the page, which keeps reading. It is announced once.
- With reduced motion the card appears without moving and the page dims in small steps.

## Copy

- Say what happens to the text ("Your browser sends the text it reads to the company that makes the voice"), not "cloud" or "enhanced".
- The end of the timer is an offer: no goal, no count, no "time for bed".

## Don't

- Don't pick an online voice as a fallback, even when the language has no other.
- Don't put a filled button in the footer: the page is the subject.
- Don't dim beyond 20%, and don't use `.sr-dim` for anything else.

## Events

| Event | Detail | Use |
| --- | --- | --- |
| `reader-listen:sentence` | `tocItem`, `jumped`, `volume` | Before each sentence. `preventDefault()` pauses before it; `volume` can be lowered. |
| `reader-listen:state` | `playing` | The voice started or paused |
| `reader-pace:left` | `minutes` | Minutes to the end of the chapter, with each page |
| `reader-sleep:resume` | | "Keep listening" was chosen |
