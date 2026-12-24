# Passage and Returning highlights

A highlighted passage shown outside the reader (`.sr-passage`), and the row of passages that come back on the home page (`.sr-returning`). Issue #165.

## When to use

- Passage: the Highlights page, where the reader comes to reread. The quote is set as in the book: reading face, the color of the highlight as a fill, a solid underline.
- Returning: once, at the top of the home page, one to three passages.

When not to use:

- In the reader's drawer and on the book page: `.sr-annot` (HighlightPopover) stays, it is denser and marks passages that were not found.

## ViewComponents

| Component | Renders |
| --- | --- |
| `Annotations::PassageComponent(annotation:, marked:, openable:)` | One passage with its note, color in words, chapter and "Open in the book". `marked` is the text and note with the words searched in `<mark>`; `openable: false` removes the link when the book is missing or removed. |
| `Annotations::ReturningComponent(returns:)` | The titled section. Renders nothing for an empty list: no empty state, no placeholder. |
| `Annotations::ReturnComponent(highlight_return:, focus:)` | One place in the row: the passage and its two answers, or the sentence that replaces them. |

## Tokens

- `font-reading` 20/32 for the quote, the only use of the reading face outside the reader: it is the book's text, never interface text.
- `--hl-*`: fill at 22%, underline at full strength, searched words at 32% and weight 500. Text on the fill is at least 4.5:1 in light, dark and sepia (measured in a browser).
- `line` between passages and between columns; no card, no shadow.

## Layout

- Returning: three columns of one page from 1024px, two and the start of the third from 640px, one and the start of the next below. The row scrolls sideways and snaps; tabbing to an answer brings its passage into view. A single passage takes the full width.
- A quote is cut at six lines in the row, never on the Highlights page. Paragraphs are kept on the page and joined in the row.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Show again later | "You'll see it again on January 7." replaces the passage | Turbo Stream, or a redirect with a notice without JavaScript |
| Not this one | "This one won't come back." and Undo replace the passage | same |
| Nothing today | The whole section is absent | empty list |
| Book not available | Neutral pill under the book title, passages stay readable, no link | `openable: false` |

## Accessibility

- The color is named in words next to each passage on the page.
- After an answer, focus moves to the sentence or to Undo; after Undo, to the first answer of the passage.
- Both answers are described by the title of the book, so three "Not this one" buttons can be told apart.
- Buttons and "Open in the book" are 44px high. No motion of its own.

## Copy

- No count of what was answered, missed or left, no streak, no praise.

## Don't

- Don't refill the row when a passage is answered: the day has three at most.
- Don't show a passage that is ahead of the reader's position.
