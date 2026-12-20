# DropdownMenu

A popover list of actions or options opened from a button, with icons, a checked mark for the current option, separators and a danger item.

## When to use

- Secondary actions on a book, series or library (Edit metadata, Add to collection, Download, Delete).
- Small option sets that act at once: sort order, grid or list view, with a check on the current one.

When not to use:

- A value submitted with a form: use Select.
- Navigation between pages: use links, Tabs or the sidebar.
- Fewer than 3 actions: show them as buttons.

## ViewComponent

`Sr::DropdownMenuComponent`

| Param | Values | Default |
| --- | --- | --- |
| `label:` | Accessible name of the menu ("Actions for Moby-Dick") (required) | |
| `id:` | Popover id | generated |
| `placement:` | `:bottom_start`, `:bottom_end` | `:bottom_start` |

Slots:

- `with_trigger`: the button (usually `Sr::ButtonComponent` or `Sr::IconButtonComponent`); the component adds `popovertarget`, `aria-haspopup="menu"` and `aria-expanded`.
- `with_item(label:, icon: nil, href: nil, method: nil, danger: false, disabled: false, checked: nil, role: :menuitem)`: `role` is `:menuitem`, `:menuitemradio` or `:menuitemcheckbox`; `checked:` renders `aria-checked`.
- `with_separator`.
- `with_group_label(text:)`: a small `ink-muted` heading, `.sr-menu__label`.

## Markup

```html
<button type="button" class="sr-btn sr-btn--secondary" popovertarget="sort-menu"
        aria-haspopup="menu" aria-expanded="true">Sort: Title</button>
<div class="sr-menu" id="sort-menu" popover role="menu" aria-label="Sort books">
  <button type="button" class="sr-menu__item" role="menuitemradio" aria-checked="true">Title</button>
  <button type="button" class="sr-menu__item" role="menuitemradio" aria-checked="false">Author</button>
  <hr class="sr-menu__sep">
  <button type="button" class="sr-menu__item sr-menu__item--danger" role="menuitem">Delete book</button>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `surface` panel, `line` border, `elevation-md`, 6px padding, 44px items | `.sr-menu`, `.sr-menu__item` |
| Hover | Item gets `sunk` background | `:hover` |
| Focus | Item gets `sunk` and the 3px `focus` ring drawn inside (offset -3px) | `:focus-visible` |
| Active | No style of its own | |
| Disabled | `ink-subtle` text, no hover background | `disabled` or `aria-disabled="true"` |
| Loading | The item that posts is disabled by Turbo while the request runs | `disabled` |
| Error | Not applicable; failures show a Toast | |
| Open | Popover shown in the top layer | `:popover-open`, `aria-expanded="true"` on the trigger |
| Checked | Accent check mark at the end of the item | `aria-checked="true"` |
| Danger | `danger` text and icon | `.sr-menu__item--danger` |

## Stimulus and Turbo

- Native `popover` plus `popovertarget` gives opening, closing, Escape and light dismiss for free. A `menu` controller adds what the platform does not: focus the first item on open, Arrow keys, Home, End and type-ahead, `aria-expanded` sync on `toggle` events, and return focus to the trigger.
- Positioning: CSS anchor positioning. `.sr-menu[popover]` opens below the trigger towards the inline end; `.sr-menu--end` opens towards the inline start, for a trigger at the end of a row. Give the trigger `anchor-name` and the menu the matching `position-anchor`.
- Items that change data are `button_to` forms (Turbo handles PATCH and DELETE); the response is a Turbo Stream (replace the card, append a Toast). Destructive items open a Modal.

## Account menu

The app header from `lg` groups the account and admin links in a menu opened by an account button
(`app/views/shared/_header.html.erb`, `menu` Stimulus controller).

- Trigger: `sr-btn sr-btn--ghost` with a `.sr-avatar` (the user's initial on `accent-soft`, `aria-hidden`), the word "Account" (visually hidden below `2xl`, where the row is tight) and a chevron. `aria-haspopup="menu"`, `aria-expanded`, `aria-controls`.
- Menu: `.sr-menu.sr-menu--end`, `role="menu"` labelled by the trigger. A `.sr-menu__head` (`role="none"`) shows the avatar and "Signed in as" with the email address: the email never shows in the header row itself.
- Order: Upload books, Statistics, API tokens, Account; a separator; admins only, a `role="group"` under an "Administration" `.sr-menu__label` (Manage libraries, Problem files and Duplicates with their count pills, Admin); a separator; Sign out last.
- Below `lg` the same links (`shared/_account_nav`) render as nav items in the menu bottom sheet.

## Accessibility

- APG menu button: trigger has `aria-haspopup="menu"` and `aria-expanded`; the menu has `role="menu"` and a label; items are `menuitem`, `menuitemradio` or `menuitemcheckbox`.
- Arrow Down on the trigger opens and focuses the first item; Escape closes and returns focus; Tab closes the menu.
- Icons are decorative (`aria-hidden`); the checked mark is exposed through `aria-checked`, not the drawing.

## Don't

- Don't put form fields inside a menu.
- Don't nest submenus.
- Don't put the danger item anywhere but last, after a separator.
