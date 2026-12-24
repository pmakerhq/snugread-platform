# YearPoster

The poster of a year in reading: the year in Young Serif, a bookmark ribbon, the covers on oak planks and the sentences of the page. It is drawn in the browser, and the preview is the file that gets saved.

## When to use

- The year page (`/stats/years/:year`), once, beside the summary. Not elsewhere.

## ViewComponent

`Stats::YearPosterComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `year:` | `YearInReading` | A year that is not over says "so far". |
| `books:` | `Book` list with covers preloaded | The first shelf of the page, in its order. 48 covers at most, then "And 12 more" in words. |
| `lines:` | Strings | The sentences of the page. The first one is set in Young Serif, the others in the interface face. |

The poster says nothing the page does not show: no name, no email address, no address of the server.

## Drawing

- 1200 by 1800 pixels (2:3, the ratio of a cover), by `year_poster_controller.js` on a `<canvas>`. Colors are the role tokens of the current theme (`paper`, `ink`, `ink-muted`, `accent`, `shelf`, `cover-N`), read from the canvas: the poster follows light, dark and sepia, and is drawn again when the system theme changes.
- The words stand on the bottom margin; the shelves take the space left. Covers are as large as that space allows, so one book fills the poster as well as forty.
- A book without a cover, or whose cover cannot be loaded, gets its generated cover.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Drawing | Empty `paper` frame, Download disabled | `disabled` |
| Ready | Poster drawn, Download enabled | `disabled` removed |
| Without JavaScript | The whole block is absent, the page is complete without it | `hidden` on `.sr-poster` |

## Accessibility

- The canvas is `role="img"`, named by the sentences it shows. The same words and covers are on the page as text and links.
- Nothing animates.

## Don't

- Don't add a share button, a public link or an upload: the file goes to the reader's device, and what happens next is up to them.
- Don't put a figure on the poster that the page does not have, or a comparison with another year.
