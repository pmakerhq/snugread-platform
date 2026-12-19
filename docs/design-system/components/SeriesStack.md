# SeriesStack

A series shown as a small fanned stack of its first three volumes, with the series name and progress through it.

## When to use

- The Series index, an author page, and "Incomplete series" smart shelves.
- Not for a single book (use BookCard) or for a collection of unrelated books (collections use a BookCard grid; the stack implies reading order).

## ViewComponent

`Sr::SeriesStackComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `series:` | `Series` | Required. Name, author, ordered volumes. |
| `read_count:` | Integer or `nil` | "7 read" for the current user. |
| `volumes:` | up to 3 `Book` | Defaults to the first three by series number. One or two volumes render one or two covers. |
| `missing:` | `false`, `true` | Adds a warning StatusPill "Missing volumes" under the meta line (smart shelf "Incomplete series"). |

No slots.

## Markup

```erb
<a class="sr-series" href="<%= series_path(series) %>">
  <span class="sr-series__stack">
    <span style="background:var(--cover-3)"><span class="sr-book__generated" aria-hidden="true">La Fortune des Rougon</span></span>
    <span style="background:var(--cover-1)"></span>
    <span style="background:var(--cover-5)"></span>
  </span>
  <span class="sr-series__name">Les Rougon-Macquart</span>
  <span class="sr-series__meta">Émile Zola, 20 volumes, 7 read</span>
</a>
```

With real covers, each stack child holds an `<img>` (Active Storage variant). Only the front cover shows a generated title.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Three covers tilted -3, 2 and 7 degrees | `.sr-series__stack > :nth-child(n)` |
| Hover | Second and third covers fan further out (5 and 12 degrees, slide right) | `.sr-series:hover` |
| Focus | 3px `focus` ring around the whole card; the fan should follow (see report) | `:focus-visible` |
| Active | n/a | n/a |
| Disabled | n/a | n/a |
| Loading | One `.sr-skel--cover` 120px wide and two `.sr-skel--line` | Skeleton |
| Error | Missing cover images fall back to generated covers | server side |
| Incomplete | Warning pill "Missing volumes" with icon | `missing: true` |

## Stimulus and Turbo

- A plain link; no controller.
- The Series index paginates with `pagy` and Turbo Frames (`turbo_frame_tag "series_page"`); a "Load more" link targets the next frame.

## Accessibility

- One link; its name is the series name followed by the meta line. Stack covers are decoration (`aria-hidden` on generated text).
- Counts use `tabular-nums` and real words ("20 volumes, 7 read").
- Reduced motion: no fan animation (see report about the hover rule still applying).

## Don't

- Don't show more than three covers in the stack.
- Don't put a title on the back covers; it peeks out as stray letters.
- Don't use the stack for collections; it suggests reading order.
