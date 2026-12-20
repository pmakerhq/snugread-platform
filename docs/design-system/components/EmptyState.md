# EmptyState

A calm, centered message when there is nothing to show yet: a line icon in a soft tinted disc, a display title, one sentence and one action.

## When to use

- A library with no books, a collection or reading list with no books, a search or filter with no results, a smart shelf that is empty.
- Not for errors (use ErrorState) and not while content loads (use Skeleton).

## ViewComponent

`Sr::EmptyStateComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `title:` | String | Display font, sentence case. |
| `text:` | String | One or two sentences, what to do next. |
| `art:` | `:book_stack` (default), `:search`, `:open_book`, `:lamp` | Heroicon (outline) `rectangle-stack`, `magnifying-glass`, `book-open`, `light-bulb`, 44px at stroke 1.5, in `accent-ink` on a 96px `accent-soft` disc. |
| `heading:` | `:h2` (default), `:h1`... | The title's heading level. |
| `size:` | `:page` (default), `:inline` | `:inline` drops the art for small panels. |

Content: the action (one button or link). Other HTML attributes (`class:`, `role:`) go on the wrapper. A second, quieter link is allowed only as text inside `text`.

## Markup

```erb
<div class="sr-empty">
  <span class="sr-empty__art" aria-hidden="true"><svg class="sr-icon">...</svg></span>
  <h2 class="sr-empty__title">Your library is empty</h2>
  <p class="sr-empty__text">Upload a few books or point SnugRead at a folder. Covers, authors and series fill in on their own.</p>
  <a class="sr-btn" href="/uploads/new"><svg class="sr-icon" aria-hidden="true">...</svg>Upload books</a>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Art disc, title, text and one action centered, max 520px | `.sr-empty`, `.sr-empty__art` |
| Hover | Only on the action | `.sr-btn:hover` |
| Focus | Only on the action | `:focus-visible` |
| Active | Only on the action (scale 0.97) | `.sr-btn:active` |
| Disabled | Action disabled when the user may not act (not an admin): text explains who can | `disabled` / `aria-disabled` |
| Loading | n/a, show Skeleton instead | n/a |
| Error | n/a, show ErrorState instead | n/a |
| Empty library | Book stack art, primary "Upload books" | `art: :book_stack` |
| No results | Search art, title quotes the query, secondary "Search all libraries" or "Clear filters" | `art: :search` |

## Stimulus and Turbo

- None. The empty state is the server's render when the collection is empty.
- When a search frame returns no results, the frame renders this component; no client logic.
- When the first import finishes, a Turbo Stream `replace` swaps the empty state for the grid.

## Accessibility

- The title is a real heading at the right level for the page.
- The art is `aria-hidden`.
- The action names the verb: "Upload books", not "Get started".

## Don't

- Don't add a second primary button; one action, the most useful one.
- Don't use mascots, stock illustrations, filled color art or ad-hoc inline SVG; the art is always a Heroicon from the list above.
- Don't blame the user ("You have no books"); describe the state and the next step.
