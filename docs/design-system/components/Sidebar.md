# Sidebar

The desktop app navigation: brand, main sections with counts, the user's libraries, and Settings at the bottom.

## When to use

- Every signed-in desktop and tablet landscape page (from the `lg` breakpoint, 1024px). Below it, the BottomBar replaces it.
- Not inside the reader, which is full-bleed with its own toolbar, and not on sign-in or the setup wizard.

## ViewComponent

`Sr::SidebarComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `current:` | `:home`, `:library`, `:series`, `:authors`, `:collections`, `:reading_lists`, `:stats`, `:settings`, or a `Library` | Sets `aria-current="page"`. Defaults from the controller name. |
| `libraries:` | `Library` relation | Rendered under "Libraries". |
| `counts:` | Hash | Cached counts (`Rails.cache`, Solid Cache), keyed by section. |

Slots: `items` (`Sr::NavItemComponent`, params `label:`, `icon:`, `href:`, `count:`, `current:`), `footer` (defaults to Settings).

## Markup

```erb
<nav class="sr-sidebar" aria-label="Main">
  <a class="sr-sidebar__brand" href="/">Snug<span>Read</span></a>
  <a class="sr-nav-item" href="/books" aria-current="page">
    <svg class="sr-icon" aria-hidden="true">...</svg>Library<span class="sr-nav-item__count">1,284</span>
  </a>
  ...
  <h2 class="sr-sidebar__group" id="libraries-heading">Libraries</h2>
  <div role="group" aria-labelledby="libraries-heading">
    <a class="sr-nav-item" href="/libraries/1">...Novels<span class="sr-nav-item__count">962</span></a>
  </div>
  <a class="sr-nav-item" href="/settings">...Settings</a>
</nav>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Items on `sunk`, icons `ink-muted`, counts `tabular-nums` | `.sr-nav-item` |
| Hover | Background `raised` | `.sr-nav-item:hover` |
| Focus | 3px `focus` ring | `:focus-visible` |
| Active (current page) | Background `raised`, weight 600, `elevation-sm`, icon in `accent` | `aria-current="page"` |
| Disabled | n/a; sections the user cannot see are not rendered | n/a |
| Loading | Counts render from cache; a missing count shows nothing rather than a spinner | server side |
| Error | A library whose folder is unmounted shows a warning icon before the count and "Folder unavailable" in its title attribute and on its page | server side |

## Stimulus and Turbo

- Plain links, Turbo Drive. The `<nav>` is re-rendered with each page so `aria-current` stays correct; don't mark it `data-turbo-permanent`.
- Counts update after imports through `turbo_stream_from :library` and `turbo_stream.update "nav_count_library"`.
- No collapse controller in V1. Below `lg` the sidebar is `hidden` with Tailwind and the BottomBar shows.

## Accessibility

- `<nav aria-label="Main">`; the libraries group has a real heading.
- The current page is marked with `aria-current="page"` and differs by weight, shadow and icon color, not by color alone.
- Counts are read as part of the link ("Library 1,284").
- Order of items matches the visual order; Settings stays last.

## Don't

- Don't add uppercase or tracked group labels; "Libraries" is sentence case.
- Don't badge counts in `accent`; counts are information, not alerts.
- Don't nest a second level of navigation; series and authors have their own pages.
