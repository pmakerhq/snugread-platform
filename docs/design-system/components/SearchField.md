# SearchField

A rounded search box with an open suggestion list grouped into Books, Authors and Series, matching text underlined in accent, and a last option to run a full-text search.

## When to use

- The library search in the app header and on mobile: titles, authors, series, then full text (SQLite FTS5).
- Any picker over a large set that needs typing (choose an author or a series in metadata editing), with the same parts.

When not to use:

- Filtering a short visible list: a plain TextField with `type="search"` that filters on submit.
- Picking from a few fixed values: Select.

## ViewComponent

`Sr::SearchFieldComponent`

| Param | Values | Default |
| --- | --- | --- |
| `url:` | Results page the form submits to (GET) | `search_path` |
| `suggestions_url:` | Endpoint that renders the suggestion list into a Turbo Frame | `search_suggestions_path` |
| `name:` | Query param | `"q"` |
| `value:` | Current query | `nil` |
| `label:` | Accessible label (visually hidden) | `"Search library"` |
| `placeholder:` | Hint | `"Search titles, authors, series"` |

The suggestion list is a separate `Sr::SearchSuggestionsComponent.new(query:, books:, authors:, series:)` rendered by the suggestions endpoint, with one group per non-empty collection.

## Markup

```html
<form role="search" class="sr-search" action="/search" data-controller="combobox">
  <label class="sr-sr-only" for="q">Search library</label>
  <div class="sr-search__box">
    <svg class="sr-icon" viewBox="0 0 24 24" aria-hidden="true">...</svg>
    <input class="sr-search__input" id="q" name="q" type="search" value="mo" autocomplete="off"
           role="combobox" aria-expanded="true" aria-controls="search-list"
           aria-autocomplete="list" aria-activedescendant="opt-1">
    <button type="button" class="sr-icon-btn" aria-label="Clear search">...</button>
  </div>
  <turbo-frame id="search_suggestions">
    <ul class="sr-search__list" id="search-list" role="listbox" aria-label="Suggestions">
      <li role="group" aria-labelledby="grp-books">
        <div class="sr-search__group" id="grp-books">Books</div>
        <div class="sr-search__option" role="option" id="opt-1" aria-selected="true">
          <span class="sr-search__thumb" style="background: var(--cover-2)"></span>
          <span><mark>Mo</mark>by-Dick</span>
        </div>
      </li>
    </ul>
  </turbo-frame>
</form>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | 48px pill, 2px `line-strong` border, search icon in `ink-muted` | `.sr-search__box` |
| Hover | Border goes to `ink-muted`, like inputs | `:hover`
| Focus | Box border and 3px outline in `focus`. The inner input draws no ring of its own | `:focus-within` |
| Active | Not applicable | |
| Disabled | Not defined; search is never disabled | |
| Loading | Keep the previous list until the frame updates; the frame gets `aria-busy="true"` from Turbo | `turbo-frame[aria-busy]` |
| Error | Not applicable; an empty result shows one non-selectable line "No books match “xyz”" | |
| Open | List under the box, `surface`, `elevation-md`, `radius-md` | `aria-expanded="true"` |
| Highlighted option | `accent-soft` background | `aria-selected="true"` on the option |
| Match | Bold, underlined in `accent`, 3px offset | `<mark>` inside the option |

## Stimulus and Turbo

- Suggestions are server rendered: a `combobox` controller debounces input (200ms), sets the Turbo Frame `src` to `suggestions_url?q=...`, and the endpoint renders `Sr::SearchSuggestionsComponent`. Highlighting with `<mark>` is done server side (escape, then wrap matches).
- Keyboard and ARIA: `@github/combobox-nav` handles Arrow Up and Down, Enter, `aria-activedescendant` and `aria-selected`; check its maintenance status before adding. The controller adds Escape (close, then clear) and closes on outside click.
- Enter with no highlighted option submits the form to the full results page (FTS5). Each option is a link, so Enter follows it with Turbo Drive.
- `hotwire_combobox` (Rails gem) is the all-in-one alternative if a ready-made combobox is preferred; its markup would need restyling to `.sr-search__*`.

## Accessibility

- APG combobox with listbox popup: `role="combobox"` on the input, `aria-expanded`, `aria-controls`, `aria-activedescendant`; focus stays in the input.
- Groups use `role="group"` with `aria-labelledby` pointing at the visible group label.
- A polite live region announces the count: "6 suggestions".
- Matches are bold and underlined, not only colored.
- `role="search"` on the form makes it a landmark; the label is visually hidden but present.

## Don't

- Don't move focus into the list; use `aria-activedescendant`.
- Don't fetch on every keystroke without debounce.
- Don't build the highlight with `html_safe` on raw input.
- Don't hide the "Search all books" option: it is the way to full-text results.
