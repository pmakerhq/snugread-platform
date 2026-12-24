# ListRow

A dense row for one book: small cover, title, metadata line, a status pill and a "More actions" button.

## When to use

- List view of the library (toggle beside the grid), search results with many hits, the Problem files page, duplicates review, collections in list view.
- Not when covers matter most (use BookCard), and not for reordering (use DragItem, which shares the same thumb and text parts).

## ViewComponent

`Sr::ListRowComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `book:` | `Book` | Required. |
| `meta:` | String or `nil` | Defaults to "Author, FORMAT, N pages". |
| `status:` | `:not_started`, `:reading`, `:finished`, `:duplicate`, `:problem` | Rendered as a StatusPill with icon and word. |
| `selected:` | `false`, `true` | In select mode; sets `aria-selected` on a grid row. |

Slots: `actions` (optional) replaces the default "More actions" DropdownMenu; `end` (optional) adds content before it, for example a file size on the Problem files page.

Job rows (Background activity page) reuse the row markup without `Sr::ListRowComponent`: the thumb is the book's cover, or a 40px muted icon (folder for a library, cog otherwise); the title says what the job does in plain words; the meta line links the book and adds a time; the end holds one pill, a time, or Retry and Discard buttons, and wraps under the text below `sm`.

## Markup

```erb
<ul aria-label="Books">
  <li class="sr-row">
    <span class="sr-row__thumb" style="background:var(--cover-4)" aria-hidden="true"></span>
    <span class="sr-row__main">
      <a class="sr-row__title" href="/books/12">Les Misérables</a>
      <span class="sr-row__meta">Victor Hugo, EPUB, 1,463 pages</span>
    </span>
    <span class="sr-row__end">
      <span class="sr-pill sr-pill--reading"><svg class="sr-icon">...</svg>Reading, 64%</span>
      <button class="sr-icon-btn" type="button" aria-label="More actions for Les Misérables" popovertarget="row-12-menu">...</button>
    </span>
  </li>
</ul>
```

The thumb is an `<img>` from an Active Storage variant when the book has a cover.

Search results add an optional `.sr-row__snippet` line under the meta line: up to two lines of muted text where `<mark>` matches are bold, underlined in `accent` on an `accent-soft` background (never color alone). The snippet is HTML-escaped on the server before the `<mark>` tags are added.

A result found by what it is about starts its snippet with `.sr-row__reason`, the reason in `ink` semibold: "What it is about:", "How it begins:", "A page you have read, in “Chapter 3”:". The snippet then has three lines at most.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | 64px min height, hairline between rows | `.sr-row + .sr-row` |
| Hover | Row background `raised` | `.sr-row:hover` |
| Focus | Ring on the title link or the actions button, not on the row | `:focus-visible` on children |
| Active | n/a | n/a |
| Disabled | n/a | n/a |
| Loading | Skeleton row: thumb block, two lines, pill block | Skeleton |
| Error | `:problem` status: danger pill "Unreadable" with icon; meta shows the error | `status:` |
| Selected | Row background `accent-soft` (pair it with a checked checkbox, see report) | `aria-selected="true"` inside `role="grid"` |
| Truncated | Title and meta end with an ellipsis on one line; full title in the link name | `.sr-row__title` overflow |

## Stimulus and Turbo

- Rows are server rendered and paginated with `pagy`; infinite scroll is a Turbo Frame "Load more" link with `loading="lazy"`.
- Status and progress updates arrive by `turbo_stream_from current_user, :progress` replacing the row's `dom_id`.
- The "More actions" menu is a native `popover` (see DropdownMenu); no menu library.
- Select mode: `@stimulus-components/checkbox-select-all`.

## Accessibility

- Plain list (`<ul>`) by default. Only in select mode does the list become `role="grid"` with `aria-selected` rows and arrow key navigation.
- The title link is the main target; the whole row is not a link because it contains a button.
- Every status pill has an icon and a word.
- The actions button names the book: "More actions for Les Misérables".

## Don't

- Don't make the whole row an `<a>` when it holds buttons.
- Don't show a number alone in the pill ("64%"); say "Reading, 64%".
- Don't put more than one pill and one button at the end; extra actions go into the menu.
