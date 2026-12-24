# QuoteSheet

Shares the selected passage as an image or as text (`Reader::QuoteSheetComponent`, `reader-quote` controller). Opened by the "Share quote" action of the selection popover, on a BottomSheet.

## The image

- Drawn in the browser on a canvas, never sent to the server. The preview is the file.
- 1200 x 1200, in the colors of the reader's theme: `paper` ground, `ink` words in Young Serif, an `accent` ribbon over the first line, then cover, title (`ink`) and author (`ink-muted`) in Atkinson Hyperlegible Next.
- The words go from 88px down to 36px to fit the square. A longer passage makes the image taller, up to 1920px, then ends with "…" and the sheet says that the text has all of it.
- A passage in a right-to-left script is laid out from the right, with the ribbon, cover and title. Without a cover, the title starts at the margin.

## Actions

| Device | Primary | Then |
| --- | --- | --- |
| Can share files (HTTPS) | Share image | Download image, Share as text |
| Can share text only | Download image | Share as text |
| Neither, or plain HTTP | Download image | Copy as text |

The text is the passage, a blank line, then title and author.

## Accessibility

- The canvas has `role="img"` and the whole passage as its label.
- Copying is confirmed in words in a `role="status"` line; a share that fails says so in the same place.

## Don't

- Don't add an address or an advert to the image.
- Don't offer fonts and layouts to choose from: the reader's theme is the choice.
