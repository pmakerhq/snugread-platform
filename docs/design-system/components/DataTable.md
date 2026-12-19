# DataTable

A real `<table>` for admin lists with several attributes per row: a sticky header row, aligned columns, row hover, an inline details disclosure and per-row actions.

## When to use

- Problem files, duplicate comparison, import logs: lists an admin scans and acts on row by row.

When not to use:

- Browsing books: use the grid or ListRow.
- Two or three attributes per item: ListRow.

## Markup

No ViewComponent: the table is plain markup around `.sr-table`; the row of a given screen is its own ViewComponent (e.g. `ProblemFileRowComponent`).

```html
<div class="sr-table-wrap">
  <table class="sr-table">
    <caption class="sr-sr-only">Problem files</caption>
    <thead>
      <tr>
        <th scope="col">Library</th>
        <th scope="col">Path</th>
        <th scope="col" class="sr-table__num">Size</th>
        <th scope="col"><span class="sr-sr-only">Actions</span></th>
      </tr>
    </thead>
    <tbody>
      <tr>
        <td>Novels</td>
        <th scope="row" class="sr-table__path">fiction/broken.epub</th>
        <td class="sr-table__num">1.2 MB</td>
        <td class="sr-table__actions"><button class="sr-btn sr-btn--secondary">Retry</button></td>
      </tr>
    </tbody>
  </table>
</div>
```

Parts: `.sr-table-wrap` (scroll container, 70vh max, rounded, bordered), `.sr-table`, `.sr-table__path` (mono, wraps anywhere), `.sr-table__num` (right aligned, tabular), `.sr-table__actions` (right aligned), `.sr-table__details` (a `<details>` with a `<summary>` link-style toggle and a mono `<code>` block).

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `surface` ground, `line` row separators, header 14px 600 `ink-muted` | `.sr-table` |
| Sticky header | Header stays at the top of the scroll container | `position: sticky` |
| Row hover | `hover` background | `tbody tr:hover` |
| Focus | 3px `focus` ring on buttons, links and summaries | `:focus-visible` |
| Expanded details | `<code>` block on `sunk` | `details[open]` |
| Row state | A row can swap its action for a StatusPill (for example "Queued") | Turbo Stream |
| Empty | Replace the whole table with EmptyState | |

## Accessibility

- Real table: `<caption>` (visually hidden), `<th scope="col">`, first cell of each row is `<th scope="row">`.
- Action buttons carry an `aria-label` naming the row ("Retry fixtures/broken.epub").
- Times use `<time datetime>`; long paths wrap and keep the full value in `title`.
- Untrusted text (file errors) is always escaped.
- 44px targets in action cells and summaries. On narrow screens the wrap scrolls horizontally instead of reflowing.

## Don't

- Don't use a table for layout or for fewer than three columns.
- Don't hide columns on mobile: scroll.
- Don't put color alone on a row state: icon plus word.
