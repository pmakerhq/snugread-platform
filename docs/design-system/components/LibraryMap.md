# LibraryMap

The library as shelves of books about the same things, the shelves that have something in common next to each other. Issue #167.

## When to use

- The library map (`/map`), and the "Close to here" row of one of its areas.
- Not for collections, series or smart shelves: those are chosen or computed by rule and have their own cards.

## ViewComponent

`Sr::MapAreaComponent`, one `<li>` of a `.sr-map` list

| Param | Values | Default |
| --- | --- | --- |
| `place:` | A `LibraryMap::Place`: area, counts for this user, typical books, closest areas (required) | |
| `placed:` | `true` puts it at its row and column of the map; `false` lets it flow in a row of others | `false` |

## Anatomy

1. **Shelf**: the most typical books of the area on a `shelf` plank, four covers from 1024px, three below. A book without a cover shows its generated cover with its initial.
2. **Name**: Young Serif 20/26, the only link; its `::after` covers the whole tile. Up to two subjects joined by a dot, or "Around “Madame Bovary”" when the books share none.
3. **Counts**: "43 books · 10 read" in `body-sm` `ink-muted`. Nothing when none was read.

## Layout

- `.sr-map` has four columns at every width, of 152px at least. Fewer columns on a phone would part neighbours, and the place of a shelf is what the map says.
- Below 700px or so the map is wider than the page: `.sr-map__pan` scrolls sideways, not the page, snaps to the shelves and shows the start of the next one. Tabbing to a shelf brings it into view.
- `.sr-map--row` is the free row of "Close to here": as many columns of 152px as fit.
- Shelves keep their place from one visit to the next. New books join one; everything is only drawn again once the library has changed by a quarter.

## The list

The same areas as ListRows, in the same order: name, counts, "Books such as: ..." for the covers and "Next to: ..." for the place. Tabs in `:nav` mode switch between the two; the address keeps the choice.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Hover | The name is underlined in `accent` | `.sr-area__name:hover` |
| Focus | Ring around the tile | `.sr-area__name:focus-visible::after` |
| No map (no embedding model, fewer than 24 books, still being computed) | No menu entry, the page answers 404 | `LibraryMap.available?` |

There is no loading or empty state: the map is computed beforehand.

## Accessibility

- A real list in reading order, from the top left. The covers are decorative; the List view names the books.
- Nothing is told by color or by size: counts and closeness are in words in the list.
- No motion of its own.

## Copy

- Never how many books are left to read.

## Don't

- Don't draw one dot per book: it says nothing until it is pointed at, which a finger cannot do.
