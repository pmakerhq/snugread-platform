# NotePopover

A note of the book next to its reference (`Reader::NotePopoverComponent`, `reader-footnotes` controller). EPUB, MOBI and AZW3.

## When to use

A link of the book that calls a note. The reader never leaves the page to read two lines.

When not to use: any other link of the book, which goes where it points.

## What is a note

A reference typed by the book (`epub:type` or `role`: noteref, biblioref, glossref) always is. Most books only look like it: a short label ("12", "[3]", "*") that does not start its own paragraph, and that leads to a passage which starts with the same label, leads back, or is a list item or an `<aside>` called from a superscript. Everything else, and a note that cannot be read, is followed as a link.

## Markup

```html
<div class="sr-note" popover="manual" role="dialog" aria-labelledby="reader-note-title">
  <div class="sr-note__head"><h2 class="sr-note__title" id="reader-note-title">Note 12</h2><button class="sr-icon-btn" aria-label="Close the note">...</button></div>
  <div class="sr-note__content" tabindex="-1"><iframe class="sr-note__frame" sandbox="allow-same-origin allow-scripts" title="Text of the note"></iframe></div>
  <div class="sr-note__foot"><button class="sr-btn sr-btn--ghost">Go to note</button></div>
</div>
```

The note is drawn by the document of the book in a frame as closed as the page's (the reader's Content Security Policy lets no script run), with the font, size and colors of the reader. Never copy the HTML of a book into the page of the app.

## Tokens

`surface`, `line-strong`, `radius-lg`, `elevation-lg`. 26rem wide or the screen less 8px on each side, 24rem or 60% of the screen high, then it scrolls.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Open | Under the reference, above it when there is no room | `:popover-open` |
| Go to note | Goes to the note without moving the reading position, with the way back of [SearchPanel](SearchPanel.md) | `reader:peek` |

## Accessibility

- The focus enters the note, so a screen reader reads it and the arrow keys scroll it. Escape, the close button and the note's own way back close it and give the focus back to the reference.
- Turning the page or a tap outside closes it.
