# Shelf

A single row of book covers standing on a wooden plank, with titles under the plank: the home page's signature band.

## When to use

- One curated row: "Continue reading", "Recently added", a smart shelf such as "Incomplete series" on the home page.
- Not for a full library grid with pagination (use a BookCard grid without the plank), and never for more than one row: a plank under a wrapped grid reads as a bookcase that fell over.

## ViewComponent

`Sr::ShelfComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `title:` | String | Section heading, rendered as `.sr-h3` with a "See all" link. |
| `books:` | `Book` relation | Limited to `count`. |
| `count:` | `4`, `6` (default), `8` | Columns. Phones scroll horizontally with about 3 covers visible (the row needs `grid-auto-flow: column` with fixed column widths there, not the `auto-fill` template). |
| `see_all_path:` | String or `nil` | Link beside the title. |

Slots: `empty` (optional) rendered instead of the row when `books` is empty, usually a small EmptyState.

## Markup

```erb
<section aria-labelledby="recent-title">
  <h2 class="sr-h3" id="recent-title">Recently added</h2>
  <div class="sr-shelf" style="grid-template-columns:repeat(6,minmax(0,1fr))">
    <a class="sr-book" href="/books/12" aria-label="Moby-Dick, Herman Melville, reading, 12%">
      <span class="sr-book__cover" style="background:var(--cover-2)">...</span>
    </a>
    ...
  </div>
  <div class="sr-shelf__plank"></div>
  <div class="sr-shelf" style="grid-template-columns:repeat(6,minmax(0,1fr));align-items:start" aria-hidden="true">
    <div class="sr-book"><span class="sr-book__title">Moby-Dick</span>...</div>
  </div>
</section>
```

The covers row and the captions row share one column template so titles line up under their covers. The captions live in a second grid (hidden from assistive tech, the link carries the full name), so both grids must keep identical column templates and gaps.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Covers bottom-aligned on a 14px `shelf` plank with a soft drop shadow | `.sr-shelf`, `.sr-shelf__plank` |
| Hover | The hovered cover opens on its spine | `.sr-book:hover .sr-book__cover` |
| Focus | Cover opens, 3px `focus` ring around the cover link | `.sr-book:focus-visible` |
| Active | n/a | n/a |
| Disabled | n/a | n/a |
| Loading | Six `.sr-skel--cover` on the plank, caption lines as `.sr-skel--line` | Turbo Frame `loading="lazy"` placeholder |
| Error | The frame shows a one-line `.sr-banner--danger` with "Try again" instead of the row | `turbo:frame-missing` or a failed frame |
| Empty | `empty` slot replaces covers and plank | component logic |

## Stimulus and Turbo

- Each shelf is a `turbo_frame_tag "shelf_recent", src: shelves_path(:recent), loading: :lazy`, so the home page renders fast and the shelves fill in.
- New imports append to "Recently added" through `turbo_stream_from :library` (broadcast `prepend` plus removal of the last cover); no client polling.
- No custom controller. On phones the row is a horizontal scroll container with `scroll-snap-type: x mandatory`; no carousel library.

## Accessibility

- The section has a heading; the shelf row is not a list of links with duplicate names because captions are `aria-hidden` and each cover link has the full name and status.
- Plank and spine are decoration only.
- Reduced motion: covers do not open.

## Don't

- Don't let the shelf wrap to a second row; use a grid without a plank.
- Don't place titles above the plank, inside the cover column; the plank must run under the covers.
- Don't mix sizes of shelves on one page.
- Don't use a shelf on the library, series or author pages: those are full grids (`.sr-grid` of BookCards, no plank).
