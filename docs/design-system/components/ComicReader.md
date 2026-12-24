# ComicReader

Full-height page viewer for CBZ and CBR books: one page, two facing pages or a strip without gaps, from left to right or right to left, with a page slider.

## When to use

- The web reader of comic books (`Reader::ComicComponent`, `readers/comic.html.erb`). Reflowable books and PDF have their own readers.

## ViewComponent

`Reader::ComicComponent` (`book:`). It renders `Reader::ToolbarComponent` (back, title) with bookmark, display settings, page layout and Tools in its actions slot, the page stage, an error panel, and a bottom bar with first, previous, slider, counter, next, last. `reader_comic_controller.js` fills the stage from `GET /books/:id/pages`.

## Page layout panel

`Reader::ComicLayoutComponent` (`book:`), one icon button (`view-columns`) in the toolbar and a BottomSheet with `sr-sheet--clear`: the page stays lit behind it, since every choice applies at once.

| Group | Control | Kept |
| --- | --- | --- |
| Pages: One page, Two pages, Scroll | SegmentedControl, radio variant | server, per user and series (per book without a series) |
| Direction: Left to right, Right to left | SegmentedControl, radio variant | same; until chosen, the direction the file states (ComicInfo `Manga`) |
| Fit: Whole page, Full width | SegmentedControl, radio variant; disabled in Scroll | this browser (`localStorage`), it depends on the screen |
| Shift pages by one | Toggle, only while two pages show | server, per user and book: it repairs one scan |

- Two pages need a screen wider than it is tall. On an upright one the reader shows one page and a line under the choice says so.
- "Settings not saved" (`sr-pill--warning`) when a choice could not be saved; it still applies to the open page.
- Closing the panel gives the focus back to the page, so arrows and Space keep turning pages. The `reader-tools` controller does it, as for every panel of the reader (ReaderTools).

## Markup and states

- Root `.sr-comic` with `data-mode="single|double|scroll"` (what is on screen, so `single` for two pages on an upright screen) and `data-fit="height|width"`.
- `.sr-comic__spread` holds the one or two pages on screen, in reading order; its `dir` puts the first one on the right for right to left. `--ar` is the sum of the page ratios (width / height), so facing pages share one height and meet at the spine.
- The cover stands alone and a page wider than tall is shown whole, alone; pairs start again after it. "Shift pages by one" leaves the first page on screen alone, and the pages after it pair up again.
- `.sr-comic__page` is a `figure` sized by `--ar`, known from the manifest before the image loads, so nothing jumps. `data-state="loading"` breathes, `idle` is a strip page far from the screen (its image is released), `error` shows `.sr-comic__broken` (icon, "Page N could not be loaded", Try again) for that page only.
- Scroll: pages touch, 50rem wide at most, centered.
- `.sr-comic__controls` takes `dir="rtl"` for right to left: the slider and the order of the buttons mirror natively, the chevrons are flipped, the counter stays `dir="ltr"`.
- `.sr-comic__overlay` covers the stage while loading (spinner) and for errors (`sr-empty` pattern, with Download and Back to book).
- The stage is a programmatic focus target for key scrolling, never a tab stop. Tapping the middle third hides or shows the top and bottom bars (`hidden`).

## Accessibility

- Each image has `alt="Page N of M"`; page changes are announced through a polite live region ("Pages 4 and 5 of 20" for a pair); the slider has the same text in `aria-valuetext`.
- "Next page" always goes forward in the story, whatever side its button is on.
- Keys: arrows, Page Up and Page Down, Space (Shift+Space back), Home, End. From right to left the left arrow, the left tap zone and a swipe to the right go forward; Space and Page Down never change. A page taller than the screen scrolls before it turns.
- All targets are 44px. Loading animation stops under `prefers-reduced-motion`.
- Colors come from role tokens only, so light, dark and sepia work without extra rules.
