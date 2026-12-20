# Tabs

A segmented row of pill tabs on a `sunk` track, with an optional count per tab, for switching between views of the same thing.

## When to use

- Switching views of one collection: Books, Series, Authors in a library; Overview, Files, History on a book page.
- Sub-sections of Settings as navigation links (Profile, Libraries, Users, API tokens).

When not to use:

- Moving between unrelated app sections: that is the sidebar or bottom bar.
- More than about 5 options, or options that act as filters on the same list: use Select or filter chips.

## ViewComponent

`Sr::TabsComponent`

| Param | Values | Default |
| --- | --- | --- |
| `label:` | Accessible name of the tab list (required) | |
| `mode:` | `:tabs` (in-page panels, `role="tablist"`), `:nav` (links, `aria-current="page"`) | `:nav` |
| `frame:` | Turbo Frame id the nav links target | `nil` |

Slots:

- `with_tab(label:, count: nil, href: nil, selected: false, id:)`: one tab. `count` renders `.sr-tab__count` with tabular numbers.
- `with_panel(id:)`: one panel per tab, only in `:tabs` mode.

## Markup

```erb
<%= render Sr::TabsComponent.new(label: "Browse library", frame: "library_content") do |t| %>
  <% t.with_tab(label: "Books", count: "1,284", href: library_books_path(@library), selected: true) %>
  <% t.with_tab(label: "Series", count: "96", href: library_series_index_path(@library)) %>
<% end %>
```

```html
<div class="sr-tabs" role="tablist" aria-label="Browse library">
  <button type="button" class="sr-tab" role="tab" aria-selected="true" aria-controls="panel-books" id="tab-books">
    Books<span class="sr-tab__count">1,284</span>
  </button>
  <button type="button" class="sr-tab" role="tab" aria-selected="false" tabindex="-1">Series<span class="sr-tab__count">96</span></button>
</div>

<nav aria-label="Settings"><div class="sr-tabs">
  <a class="sr-tab" href="/settings/profile" aria-current="page">Profile</a>
  <a class="sr-tab" href="/settings/libraries">Libraries</a>
</div></nav>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Transparent pill, `ink-muted` label | `.sr-tab` |
| Hover | Label to `ink` | `:hover` |
| Focus | 3px `focus` ring. drawn inside the tab (`outline-offset: -3px`) so the scrolling track never clips it | `:focus-visible` |
| Active | No style of its own | |
| Disabled | Not defined; hide unavailable tabs instead | |
| Loading | The target Turbo Frame gets `aria-busy`; the selected tab moves at once | `turbo-frame[aria-busy]` |
| Error | Not applicable | |
| Selected | `raised` pill, `ink` label, `elevation-sm` | `aria-selected="true"` or `aria-current="page"` |
| Compact | 12px side padding instead of 18px, same 44px height; used by the app header browse tabs, where the row is shared with search and the account menu | `.sr-tabs--compact` |

## Stimulus and Turbo

- Prefer `:nav` mode: each tab is a link into a Turbo Frame (`data-turbo-frame`, `data-turbo-action="advance"`), so the URL, history and server rendering stay simple. The frame response renders the tabs again with the new `aria-current`.
- `:tabs` mode (panels already in the page, such as a book detail page): the `tabs` controller from tailwindcss-stimulus-components switches panels; make sure it sets `aria-selected`, `tabindex` and `hidden` rather than only classes, or wrap it in a 20-line controller that does.

## Accessibility

- `:tabs` mode follows the APG tabs pattern: Left and Right arrows move and select, Home and End jump, only the selected tab is in the tab order (`tabindex="-1"` on the others), panels have `role="tabpanel"` and `aria-labelledby`.
- `:nav` mode is a list of links in a `<nav>` with `aria-label`; `aria-current="page"` marks the current one, Tab moves between links.
- Counts are part of the name ("Books 1,284"); keep them short.

## Don't

- Don't mix `role="tab"` with links that navigate.
- Don't use tabs as a stepper for a form.
- Don't put icons only, without text, in tabs.
