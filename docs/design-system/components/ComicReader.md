# ComicReader

Full-height page viewer for CBZ and CBR books: one image per page, single page or continuous scroll, with a page slider.

## When to use

- The web reader of comic books (`Reader::ComicComponent`, `readers/comic.html.erb`). Reflowable books and PDF have their own readers.

## ViewComponent

`Reader::ComicComponent` (`book:`). It renders `Reader::ToolbarComponent` (back, title) with two toggles in its actions slot, the page stage, an error panel, and a bottom bar with first, previous, slider, counter, next, last. `reader_comic_controller.js` fills the stage from `GET /books/:id/pages`.

## Markup and states

- Root `.sr-comic` with `data-mode="single|continuous"` and `data-fit="height|width"` (display settings, saved in `localStorage`, not state classes).
- `.sr-comic__page` is a `figure` sized by `--ar` (width / height of the image, known from the manifest) so nothing jumps while images load. `data-state="loading"` shows the `sr-skel` style breathing block, `error` shows `.sr-comic__broken` (icon, "Page N could not be loaded", Try again) for that page only.
- Landscape pages (`data-landscape`) fit to width in single mode.
- Mode and fit toggles are `Sr::IconButtonComponent` with `aria-pressed` (pressed = continuous, pressed = fit width).
- `.sr-comic__overlay` covers the stage while loading (spinner) and for errors (`sr-empty` pattern, with Download and Back to book).
- The stage is a programmatic focus target for key scrolling, never a tab stop. Tapping the middle third hides or shows the top and bottom bars (`hidden`).

## Accessibility

- Each image has `alt="Page N of M"`; page changes are announced through a polite live region; the slider has `aria-valuetext`.
- Keys: arrows, Page Up and Page Down, Space (Shift+Space back), Home, End. In single page mode a tall page scrolls before the page turns. Swipe and side tap zones turn pages on touch.
- All targets are 44px. Loading animation stops under `prefers-reduced-motion`.
- Colors come from role tokens only, so light, dark and sepia work without extra rules.
