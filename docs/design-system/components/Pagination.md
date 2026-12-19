# Pagination

A row of round 44px page links with previous and next arrows, the current page filled in `ink`, and gaps for skipped ranges, driven by pagy.

## When to use

- Long lists that need stable, linkable pages: library grid (1,284 books), search results, import log, users.
- Under the list, with the range text "Books 121 to 140 of 1,284".

When not to use:

- Short lists that fit in one page (under about 60 items): show them all.
- Horizontal bands on Home ("Continue reading"): they scroll.

## ViewComponent

`Sr::PaginationComponent`

| Param | Values | Default |
| --- | --- | --- |
| `pagy:` | The pagy object (required) | |
| `label:` | Navigation landmark name | `"Pages"` |
| `frame:` | Turbo Frame id the links target | `nil` |
| `info:` | `true` renders the range text under the links | `true` |

Renders nothing when there is only one page. It builds its own markup from the pagy object's page series (numbers, the current page and gaps) and `pagy.page_url`, rather than styling pagy's built-in nav helper (see notes). No slots.

## Markup

```erb
<%= render Sr::PaginationComponent.new(pagy: @pagy, frame: "books") %>
```

```html
<nav class="sr-pagination" aria-label="Pages">
  <a href="?page=6" rel="prev" aria-label="Previous page"><svg class="sr-icon" ...></svg></a>
  <a href="?page=1" aria-label="Page 1">1</a>
  <span class="sr-pagination__gap" aria-hidden="true">&hellip;</span>
  <a href="?page=6" aria-label="Page 6">6</a>
  <span aria-current="page" aria-label="Page 7, current">7</span>
  <a href="?page=8" aria-label="Page 8">8</a>
  <span class="sr-pagination__gap" aria-hidden="true">&hellip;</span>
  <a href="?page=65" aria-label="Page 65">65</a>
  <a href="?page=8" rel="next" aria-label="Next page"><svg class="sr-icon" ...></svg></a>
</nav>
<p class="sr-muted">Books 121 to 140 of 1,284</p>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Transparent round 44px items, `ink` 16px 600 tabular numbers | `.sr-pagination a, span` |
| Hover | `sunk` background | `a:hover` |
| Focus | 3px `focus` ring, 3px offset, round | `:focus-visible` |
| Active | No style of its own | |
| Disabled | Previous on page 1, next on the last page: `ink-subtle`, not a link | `<span aria-disabled="true">` |
| Loading | The target Turbo Frame gets `aria-busy`; the grid keeps its old content until replaced | `turbo-frame[aria-busy]` |
| Error | Not applicable; an out-of-range page redirects to the last page | |
| Current | `ink` fill, `surface` text | `aria-current="page"` |
| Gap | `ink-muted` ellipsis, not focusable | `.sr-pagination__gap` |

## Stimulus and Turbo

- No controller. Links target the list's Turbo Frame with `data-turbo-action="advance"` so the URL and back button follow the page, and the frame scrolls into view (`autoscroll`, `data-autoscroll-block="start"`).
- pagy `limit` matches the grid: 60 covers per page on desktop.

## Accessibility

- `<nav>` landmark with `aria-label="Pages"`.
- The current page is a `<span>` with `aria-current="page"`, not a link to itself.
- Arrow links have `aria-label` ("Previous page", "Next page") and `rel`.
- Gaps are `aria-hidden`.
- 44px targets; on small screens keep first, last, current and its neighbours only.

## Don't

- Don't use infinite scroll for the library: pages are linkable and the footer stays reachable.
- Don't make the disabled arrow a link.
- Don't show pagination for a single page.
