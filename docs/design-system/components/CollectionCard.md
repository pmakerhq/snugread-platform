# CollectionCard

A collection as a 2x2 mosaic of its first four covers, with its name and book count underneath. One link to the collection page.

## When to use

- The collections index: one card per collection, in the `sr-grid`.

When not to use:

- A single book: use BookCard.
- A series: use SeriesStack.

## ViewComponent

`Sr::CollectionCardComponent`

| Param | Values | Default |
| --- | --- | --- |
| `collection:` | The `Collection` (name) (required) | |
| `count:` | Books still listed in the collection (excludes removed books) (required) | |
| `books:` | The books whose covers fill the mosaic; the first 4 are used (required) | |

## Markup

```html
<a class="sr-book" href="/collections/1">
  <span class="sr-mosaic">
    <span class="sr-book__cover">...</span> <!-- up to 4 covers -->
    <span class="sr-mosaic__empty"></span>   <!-- one per missing cover -->
  </span>
  <span class="sr-book__title">Summer 2026</span>
  <span class="sr-book__author">6 books</span>
</a>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `line` gutters between covers, `elevation-cover` | `.sr-mosaic` |
| Empty cell | `sunk` background (a collection with fewer than 4 books, or none) | `.sr-mosaic__empty` |
| Hover, focus | Mosaic lifts to `elevation-md`; the focus ring is the card's | `:hover`, `:focus-visible` |

## Accessibility

- The link is named by the collection name; covers are decorative (empty `alt`).
- The count is text ("6 books", "No books"), never only the mosaic.

## Don't

- Don't show more than four covers.
- Don't use it for books you can act on; the card is navigation only.
