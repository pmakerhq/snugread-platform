# StatusPill

A rounded label with a 16px icon and a word, tinted with a status color, for the state of a book, a file or an import.

## When to use

- Reading state on books and rows: Reading 42%, Finished, Not started.
- Import and file states: Analyzing, Duplicate, Import failed, Unsupported format.
- `count` for small numeric badges next to titles and filters (1,284).

When not to use:

- Clickable filters: use buttons or Tabs.
- Long messages: banner or Toast.
- Format labels on covers: `.sr-book__format`.

## ViewComponent

`Sr::StatusPillComponent`

| Param | Values | Default |
| --- | --- | --- |
| `status:` | `:reading`, `:finished`, `:not_started`, `:analyzing`, `:duplicate`, `:failed`, `:count` | (required) |
| `label:` | Overrides the word from i18n (`sr.status_pill.<status>`) | `nil` |
| `percent:` | For `:reading`, appended as ", 42%" | `nil` |
| `value:` | For `:count`, formatted with `number_with_delimiter` | `nil` |

Status to look: `reading` uses `.sr-pill--reading` with book-open; `finished` `--success` with circle-check; `not_started` default with bookmark; `analyzing` `--info` with refresh-cw; `duplicate` `--warning` with copy; `failed` `--danger` with circle-alert; `count` `--count`, no icon. No slots.

## Markup

```erb
<%= render Sr::StatusPillComponent.new(status: :reading, percent: 42) %>
```

```html
<span class="sr-pill sr-pill--reading">
  <svg class="sr-icon sr-icon--sm" viewBox="0 0 24 24" aria-hidden="true">...</svg>Reading, 42%
</span>
<span class="sr-pill sr-pill--warning"><svg ...></svg>Duplicate</span>
<span class="sr-pill sr-pill--count">1,284</span>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `sunk` background, `ink` text | `.sr-pill` |
| Hover | None: the pill is not interactive | |
| Focus | None: not focusable | |
| Active | None | |
| Disabled | Not applicable | |
| Loading | `analyzing` (info tone, refresh icon); the icon does not spin | `.sr-pill--info` |
| Book steps | `Book#live_state`: `queued` (clock), `extracting_cover` (photo), `enriching` "Looking up metadata" (cloud-arrow-down), `organizing` (folder-open), `repairing` (arrow-path, spins), all info tone | `.sr-pill--info` |
| Metadata review | `verified` "Verified" (check-badge, success tone): confirmed title and authors, written in the file, file at its layout path. `needs_review` "Needs review" (eye, warning tone): an AI suggestion waits or title and authors are only guessed. Admins only | `.sr-pill--success`, `.sr-pill--warning` |
| Error | `danger-soft` background, `danger` text and icon | `.sr-pill--danger` |
| Success, reading, warning | `success-soft`, `accent-soft` or `warning-soft` background with matching text | `.sr-pill--success`, `--reading`, `--warning` |
| On a book card | A label wider than the card wraps instead of widening the page | `.sr-book .sr-pill` |
| Count | 2px by 8px padding, tabular numbers | `.sr-pill--count` |
| Attention badge | `count` + `danger`: on the account menu button (from lg) and on the menu button (below lg), the number of things waiting for an admin (suggestions to review, duplicates, problem files, failed jobs). Visible number plus a visually hidden "3 items need your attention"; hidden at zero; updated live by Turbo Stream. Admins only | `.sr-pill--count.sr-pill--danger` |

In dark theme every `-soft` color is the same night green; pills there are told apart by icon, word and text color, which is the rule anyway.

## Stimulus and Turbo

- No controller. When a Solid Queue import job changes a book's state, it broadcasts a Turbo Stream that replaces the pill (`broadcast_replace_to`, target `dom_id(book, :status)`).

## Accessibility

- Always icon plus word; the icon is `aria-hidden`.
- Text is 14px 600 and passes AA on its tint in all themes.
- If the pill changes live and matters (import failed), the change is announced by the page's polite live region, not by the pill.
- Counts read naturally: add hidden context when the number alone is unclear ("1,284 <span class=\"sr-sr-only\">books</span>").

## Don't

- Don't use a pill without a word, or color without an icon.
- Don't make pills clickable.
- Don't spin the analyzing icon.
