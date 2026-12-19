# AuthorChip

A rounded link to an author page: initials or portrait, name and book count.

## When to use

- Under a book title on the book page, in the Authors index when it is filtered, and in search suggestions.
- Not for filter tokens that can be removed (use a FilterRow condition) and not for users of the instance (the people who sign in are users, not authors).

## ViewComponent

`Sr::AuthorChipComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `author:` | `Author` | Required. |
| `count:` | Integer or `nil` | Books by this author in the visible libraries. Hidden when `nil`. |
| `photo:` | `true` (default), `false` | Uses the Active Storage portrait when present, initials otherwise. |

Avatar color when there is no photo: `var(--cover-N)`, N from a hash of the author id, same rule as generated covers.

## Markup

```erb
<a class="sr-author" href="<%= author_path(author) %>">
  <span class="sr-author__avatar" style="background:var(--cover-1)" aria-hidden="true">JA</span>
  Jane Austen
  <span class="sr-author__count">6<span class="sr-sr-only"> books</span></span>
</a>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Pill on `sunk`, 32px avatar, count in `ink-muted` | `.sr-author` |
| Hover | Background `raised` + `elevation-sm` | `:hover` |
| Focus | 3px `focus` ring, 3px offset | `:focus-visible` |
| Active | n/a | n/a |
| Disabled | n/a (an author always has a page) | n/a |
| Loading | A 44px tall `.sr-skel` pill, 140px wide | Skeleton |
| Error | Portrait fails: initials on `cover-N` | server side |

## Stimulus and Turbo

- A plain link with Turbo Drive. No controller.
- In search suggestions the chip is rendered inside the suggestion option; selection is handled by the search combobox, not by the chip.

## Accessibility

- Accessible name: "Jane Austen 6 books" (the count has a visually hidden "books").
- Initials are `aria-hidden`; a portrait `<img>` gets `alt=""` since the name is next to it.
- Height 44px, so it is a valid touch target on its own.

## Don't

- Don't put a remove "x" on the chip; this is a link, not a token.
- Don't use avatar color to mean anything.
- Don't abbreviate names to fit; let the row wrap.
