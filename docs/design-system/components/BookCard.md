# BookCard

A book as its cover: stitched spine, format chip, reading progress, then title, author and read status underneath.

## When to use

- Library, series, collection and search result grids, and the shelf on the home page.
- In select mode (bulk edit, add to collection) the whole card becomes a `<label>` around a checkbox.
- Not for dense tables or long reading lists: use ListRow. Not for drag-to-reorder: use DragItem.

## ViewComponent

`Sr::BookCardComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `book:` | `Book` | Required. Title, authors, format, cover attachment. |
| `progress:` | `ReadingProgress` or `nil` | Fills `.sr-book__bar` and the status percentage. |
| `status:` | `:not_started`, `:reading`, `:finished` | Defaults from the current user's read status. |
| `selectable:` | `false` (default), `true` | Renders a `<label>` with `.sr-book__check` instead of a link. |
| `selected:` | `false`, `true` | Initial checkbox state in select mode. |
| `current:` | `false`, `true` | `aria-current="true"`, for "the book you just opened". |
| `size:` | `:md` (default), `:sm` | `:sm` for phone grids; it only changes the generated title size. |
| `show_library:` | `false` (default), `true` | Appends the library name to the author line, for grids that mix libraries (series page, related books). |

The cover also carries `.sr-book__position` (top right, a pill with the series volume, `1.5` for fractional ones; the full text "Series, book N" is its `title`) and, for books still being analyzed, a "Processing" `.sr-pill--info` under the author. Cards are links with `data-turbo-frame="_top"` so they leave any frame they sit in.

Slots: `badge` (optional, for example a duplicate pill rendered by the problem files page).

Covers come from Active Storage variants: `Sr::CoverComponent` renders a lazy `<img>` with `srcset` thumb (200w, 1x) and medium (400w, 2x), `width`/`height` 2:3 and the `.sr-book__cover` aspect ratio, so nothing shifts while images load and the `cover-N` color is the placeholder. The variants `thumb` and `medium` are pre-generated when the cover is attached; the book page uses `medium` and `large`. The card image has an empty `alt` (the title below names the link); the book page image uses the title as `alt`. When there is no cover, the component renders `.sr-book__generated` on `var(--cover-N)`, N = `book.id % 6 + 1`; `initial: true` shows only the title's first letter, for covers too small for a title (LibraryCard shelf). The generated title starts below the series pill and, in select grids, below the checkbox, so neither hides it.

## Markup

```erb
<a class="sr-book" href="<%= book_path(book) %>">
  <span class="sr-book__cover" style="background:var(--cover-2)">
    <span class="sr-book__generated" aria-hidden="true">Moby-Dick</span>
    <span class="sr-book__format">EPUB</span>
    <span class="sr-book__bar"><span style="width:42%"></span></span>
  </span>
  <span class="sr-book__title">Moby-Dick</span>
  <span class="sr-book__author">Herman Melville</span>
  <span class="sr-book__status sr-book__status--reading">
    <svg class="sr-icon sr-icon--sm" aria-hidden="true">...</svg>Reading, 42%
  </span>
</a>

<%# Select mode %>
<label class="sr-book">
  <span class="sr-book__cover">...
    <span class="sr-book__check sr-check"><input type="checkbox" name="book_ids[]" value="42"></span>
  </span>
  ...
</label>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Cover with `elevation-cover`, spine stitch, format chip bottom left | `.sr-book` |
| Hover | Cover opens on its spine (`rotateY(-14deg)`, 320ms) | `.sr-book:hover .sr-book__cover` |
| Focus | Same opening plus a 3px `focus` ring 6px around the card | `.sr-book:focus-visible` |
| Active | No press effect; navigation starts | n/a |
| Disabled | Not used. A missing file shows a `danger` StatusPill in the `badge` slot instead | n/a |
| Failed | "Failed" `danger` StatusPill (icon + word) under the author, no read status; the link opens the book page, which names the reason to admins | `Book#live_state` |
| Loading | Replaced by Skeleton covers while the grid loads | Skeleton component |
| Error | Cover image fails or is missing: generated cover on `cover-N` | server side fallback |
| Reading | Progress bar on the cover bottom, "Reading, 42%" in `accent-ink` with an open book icon | `.sr-book__bar`, `.sr-book__status--reading` |
| Finished | Check icon + "Finished" in `success` | `.sr-book__status--finished` |
| Not started | Circle icon + "Not started" in `ink-muted` | `.sr-book__status` |
| Selected | 3px `accent` outline around the cover, checked box | `:has(.sr-book__check input:checked)` |
| Current | Same outline as selected | `aria-current="true"` |

## Stimulus and Turbo

- Plain links, Turbo Drive navigates. No controller on a single card.
- Select mode: `@stimulus-components/checkbox-select-all` on the grid for "Select all" and the selected count; the bulk action bar is a normal form whose `book_ids[]` are these checkboxes.
- Progress and status change on another device: the grid listens with `turbo_stream_from current_user, :progress` and the server broadcasts `replace` of the card's `dom_id`.

## Accessibility

- One link per card; its name is the title text. The generated cover text is `aria-hidden` so the title is not read twice.
- Status is icon + word ("Reading, 42%"), never the bar alone.
- In select mode the card is a `<label>`, so the whole card toggles the checkbox (target far above 44px); the checkbox's name is "Select Middlemarch".
- Reduced motion: the cover does not open.

## Don't

- Don't put a checkbox or a button inside the `<a>` version; switch to the `<label>` version for selection.
- Don't show the progress bar for finished or unstarted books.
- Don't use external or stock images as placeholder covers; use the generated cover.
- Don't crop titles on the generated cover with an ellipsis; let them wrap.
