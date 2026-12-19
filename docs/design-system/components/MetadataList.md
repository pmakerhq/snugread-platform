# MetadataList

A definition list of book facts (language, publisher, ISBN, file info) in an auto-fitting grid. Empty fields are not rendered.

## ViewComponent

`Sr::MetadataListComponent.new(items: [[label, value], [label, value, :mono]])`

Entries with a blank value are dropped; with no entry left, nothing is rendered. `:mono` sets the value in the mono font, for paths and checksums.

## Markup

```html
<dl class="sr-meta">
  <div class="sr-meta__item"><dt>Language</dt><dd>en</dd></div>
  <div class="sr-meta__item"><dt>File path</dt><dd class="sr-meta__mono">zola/faute.epub</dd></div>
</dl>
```

## States

Static. Columns are at least 11rem wide and wrap by available width (one column at 360px). Long values break anywhere instead of overflowing.

## Accessibility

Native `dl`/`dt`/`dd` pairs grouped in `div`s; labels are 14px `ink-muted` on `surface` (AA in all themes).

## Don't

- Don't show a label with an empty or "Unknown" value.
- Don't use it for editable fields.

# Pagination

`Sr::PaginationComponent.new(pagy:)`: `.sr-pager` with Previous, "Page X of Y" and Next as secondary buttons (44px). A disabled end is an `aria-disabled` span, not a link. Renders nothing for a single page. Links keep the other query params (sort) and carry `rel="prev|next"`. Inside a Turbo Frame with `data-turbo-action="advance"` the URL updates.

# BookGrid

`Sr::BookGridComponent.new(books:, show_library: false)`: `.sr-grid`, `repeat(auto-fill, minmax(150px, 1fr))` with a 28px/20px gap: 2 columns at 360px, 6 at 1280px. Eager-load with `Book.with_card_data`.
