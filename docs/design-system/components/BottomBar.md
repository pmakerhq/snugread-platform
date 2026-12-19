# BottomBar

The phone navigation: five destinations pinned to the bottom of the screen, the current one marked with an ember pip.

## When to use

- Every signed-in page below the `lg` breakpoint, including the installed PWA.
- Exactly five items: Home, Library, Search, Lists (reading lists and collections), Settings.
- Not in the reader (the reader hides all chrome while reading) and not on desktop, where the Sidebar takes over.

## ViewComponent

`Sr::BottomBarComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `current:` | `:home`, `:library`, `:search`, `:lists`, `:settings` | Sets `aria-current="page"`. |

Slots: `items` (`Sr::BottomItemComponent`, params `label:`, `icon:`, `href:`, `current:`), exactly five.

## Markup

```erb
<nav class="sr-bottom-bar lg:hidden" aria-label="Main">
  <a class="sr-bottom-item" href="/" aria-current="page">
    <span class="sr-bottom-item__pip"></span>
    <svg class="sr-icon" aria-hidden="true">...</svg>Home
  </a>
  <a class="sr-bottom-item" href="/books"><span class="sr-bottom-item__pip"></span>...Library</a>
  <a class="sr-bottom-item" href="/search"><span class="sr-bottom-item__pip"></span>...Search</a>
  <a class="sr-bottom-item" href="/lists"><span class="sr-bottom-item__pip"></span>...Lists</a>
  <a class="sr-bottom-item" href="/settings"><span class="sr-bottom-item__pip"></span>...Settings</a>
</nav>
```

The page body needs bottom padding equal to the bar height (68px plus `env(safe-area-inset-bottom)`) so the last row is not hidden.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Icon and 12px label in `ink-muted` on `surface`, hairline on top | `.sr-bottom-item` |
| Hover | None (touch first); pointer devices get the focus ring only | n/a |
| Focus | 3px `focus` ring, drawn inside the item (offset -3px) so the bar does not clip it | `:focus-visible` |
| Active (current page) | Label `ink`, icon `accent`, 32px pip above the icon | `aria-current="page"` |
| Disabled | n/a | n/a |
| Loading | n/a; Turbo Drive's progress bar shows navigation | n/a |
| Error | n/a | n/a |

## Stimulus and Turbo

- Plain links with Turbo Drive. Search opens the search page with the field focused (`autofocus`), no overlay.
- No scroll-hide controller in V1; the bar stays put.
- Re-rendered with each page so `aria-current` is right; no `data-turbo-permanent`.

## Accessibility

- `<nav aria-label="Main">`, the same landmark name as the Sidebar since only one is visible.
- Every item has a visible label; icons are `aria-hidden`.
- Items are at least 56px tall and a fifth of the width wide.
- Respects `env(safe-area-inset-bottom)` for phones with a home indicator.

## Don't

- Don't add a sixth item or a floating action button over the bar.
- Don't use icon-only items.
- Don't show unread or count badges on the bar.
