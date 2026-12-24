# Audiobook

The player that keeps an audiobook and the page together, in the footer of the reader, and the panel of the book page that attaches one. Issue #169.

## When to use

- The player: an EPUB with its own narration, or an EPUB, MOBI or AZW3 with an audiobook attached. It replaces the voice of the browser ([Listen](Listen.md)): one Listen button, one `L` key.
- The panel: the page of a book whose text flows. Members see it once an audiobook is attached; admins attach, match and detach.

## ViewComponents

| Component | Renders |
| --- | --- |
| `Reader::AudiobookBarComponent` | 15 seconds back, play or pause, 30 seconds forward, chapters and speed, close. Takes the left of the footer, as the voice does. |
| `Reader::AudiobookOptionsComponent` | The `audiobook_options` BottomSheet: why it cannot play, what an estimate means, speed, chapters with their length. |
| `AudiobookPanelComponent(book:, admin:)` | Title, author, length and chapters, how closely it follows, and for admins the matching with its progress, "Choose another one" and "Detach". Without an audiobook, an "Attach an audiobook" button when a library has one. |

## The page and the audio

- The audio turns the pages. A page turned by hand moves the audio there after a moment, or moves the place where it starts again when paused. If the words being read are still on the page, nothing moves.
- A search result or a note opened on its page is shown, not read: the audio waits. Play then reads from the page on screen.
- The sentence is marked like the one of the voice, when its time is known. An estimate marks nothing: a mark on the wrong words is worse than none.
- "Estimated place", with a map pin, stays in the footer as long as the place is worked out from the chapters. The sheet says what to do about it.
- Pages that are not read aloud open the sheet, which says so and has the chapters.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Open | The buttons take the left of the footer; the time left counts the audio at its speed | `data-listening`, `data-audiobook` on the footer |
| Playing or paused | Icon and label of the button; the Listen button of the toolbar is pressed while it plays | `data-playing`, `aria-label`, `aria-pressed` |
| Estimated | "Estimated place" in the footer, the note in the sheet | `hidden` |
| Current chapter | Speaker icon and strong text in the list | `aria-current` |
| Cannot play, page not read aloud | The sheet opens with a warning banner | `hidden` |
| Panel: reading the files, matching, failed, files missing | A sentence, a Progress with the time left, a warning or danger Banner | server |

## Accessibility

- `L` plays and pauses, `Shift` with the left or right arrow moves by 15 and 30 seconds, the media keys and the lock screen do the same. Buttons are 44px.
- While the audio plays, the page announcements for screen readers are silent (`aria-live="off"`).
- An estimate is an icon and words, never a colour.
- Closing the player puts the focus back on the page.

## Copy

- Say how closely it follows ("Follows the page from its chapters, give or take a page"), not how it works.
- Name the server the audio goes to, wherever something can send it.
- "Detach", never "Delete": the files stay where they are, and the confirmation says so.

## Don't

- Don't show a timeline of the audio next to the progress of the book: one place, one bar.
- Don't hide the estimate to look more precise.

## Events

| Event | Detail | Use |
| --- | --- | --- |
| `reader-listen:sentence`, `reader-listen:state` | See [Listen](Listen.md) | The same as the voice: the sleep timer does not know which one plays. |
| `reader-audiobook:taken` | | A narrator was found: the voice of the browser leaves. |
| `reader-audiobook:place` | `locator` | The place to save while the page does not turn, with the time in `locations.fragments`. |
