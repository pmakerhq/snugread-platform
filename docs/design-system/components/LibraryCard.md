# LibraryCard

A library on the libraries index: a shelf of up to five covers standing on a plank, then the library name, its counts, its kind and what is going on in it. The name is the card's link and covers the whole card.

## When to use

- The libraries index (`/libraries`, and the home page when there are several libraries): one card per library, in a responsive grid: 1 column on phones, 2 from 768px, never 3. The page is capped at `max-w-5xl` (about 960px), so cards never stretch; three columns there would shrink five covers to about 45px, too small to tell books apart.

When not to use:

- Managing libraries (path, access, rescan, edit): the admin libraries table.
- A collection or a series: use CollectionCard or SeriesStack.

## ViewComponent

`Sr::LibraryCardComponent`

| Param | Values | Default |
| --- | --- | --- |
| `library:` | The `Library` (required) | |
| `stats:` | `Library::Stats` from `Library.stats` (one grouped query for every library) | `Library::Stats.empty` |
| `books:` | Shelf books from `Library.shelves` (one query, covers preloaded): books with a cover first, newest first; the first 5 are used | `[]` |
| `admin:` | Shows the "to review" and "problem files" links | `false` |

## Anatomy

1. **Shelf**: a `sunk` well with five places on a `shelf` plank. Each place holds a cover (`Sr::CoverComponent`, `thumb` variant, lazy, fixed 2:3 ratio so nothing shifts) or, when the book has none, its generated cover on `cover-N` showing only the title's initial in Young Serif 28px (`initial: true`): a whole title would need sub-20px display type, which the type rules forbid. Full generated covers with the title stay on BookCard and the book page. Free places are dashed `line-strong` outlines; an empty library shows its initial in Young Serif in the first one.
2. **Name**: `sr-h3` (Young Serif 20/26), the card's only main link; its `::after` stretches over the card.
3. **Counts**: books, series, authors in `body-strong`, `tabular-nums`, joined by a hidden dot. "No books yet" when empty.
4. **Details**: size on disk and "Last added 3 days ago" in `body-sm` `ink-muted`. Hidden when empty.
5. **Pills**, in two rows so neither leaves a lone pill behind. First row, what the library is and whether it is importing: kind (Managed with an archive box, External with a folder), Read-only with a lock when the library cannot be written, Importing N books (busy spinner) while the analysis runs. Second row, admins only, under a `line` hairline and only when there is something to do: "N to review" (warning, eye, links to the library filtered on Needs review) and "N problem files" (danger, links to Problem files for that library).

## Markup

```html
<article class="sr-libcard" id="card_library_1">
  <div class="sr-libcard__shelf">
    <span class="sr-book__cover">...</span>            <!-- up to 5 covers -->
    <span class="sr-libcard__slot" aria-hidden="true">N</span> <!-- free places -->
    <span class="sr-shelf__plank sr-libcard__plank" aria-hidden="true"></span>
  </div>
  <div class="sr-libcard__body">
    <h2 class="sr-h3"><a class="sr-libcard__link" href="/libraries/novels">Novels</a></h2>
    <p class="sr-libcard__counts">128 books · 12 series · 40 authors</p>
    <p class="sr-libcard__meta">1.2 GB · Last added 3 days ago</p>
    <div class="sr-libcard__pills">
      <span class="sr-pill sr-pill--info">...Managed</span>
    </div>
    <div class="sr-libcard__pills sr-libcard__pills--attention">
      <a class="sr-libcard__action" href="/libraries/novels?review=needs_review"><span class="sr-pill sr-pill--warning">...4 to review</span></a>
    </div>
  </div>
</article>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `surface`, `line` hairline, `elevation-sm`, `radius-xl` | `.sr-libcard` |
| Hover | Card rises 2px to `elevation-md`, covers rise 4px one after the other (30ms apart), name underlined in `accent` | `:hover` |
| Focus | 3px `focus` ring, 3px offset, around the whole card | `:has(.sr-libcard__link:focus-visible)` |
| Empty | Five dashed places, initial in the first, "No books yet" | no books |
| Fewer than five books | Covers then dashed places | `books:` |
| Phone (below 640px) | Four places instead of five, so covers stay readable | media query |
| No cover | Generated cover with the title's initial (decorative, `aria-hidden`) | `Sr::CoverComponent initial: true` |
| Importing | "Importing N books" info pill with a spinning icon | `stats.busy` |
| Attention (admin) | Warning and danger pills, each its own 44px link | `stats.to_review`, `stats.problems` |
| Loading | n/a: server rendered; the page morphs in place on book changes (`shared/live_books`) | |

## Accessibility

- One main link per card, named by the library name; admin links are separate, real links above the stretched one, each 44px tall.
- Covers and dashed places are decorative (empty `alt`, `aria-hidden`); every figure is also in words.
- States pair an icon with a word (kind, read-only, importing, to review, problem files).
- Reduced motion: no lift, covers stay put; only the shadow changes.
- Contrast: text on `surface` and pills on their `-soft` colors meet AA in light, dark and sepia; dashed outlines use `line-strong` (3:1).

## Don't

- Don't show more than five covers or add a sixth place.
- Don't nest links: the card is an `article` with a stretched link, not an `<a>` wrapping other links.
- Don't put management actions (rescan, edit) on the card; they live in the admin table.
