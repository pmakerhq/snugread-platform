# Button

A pill-shaped action button with one label, an optional leading icon and five variants, used for every action that is not icon-only.

## When to use

- To run an action on the current view: "Upload books", "Merge duplicates", "Resume at 42%".
- One `primary` per view. Next to it, the other actions are `secondary`, `quiet` or `ghost`.
- `danger` only for the confirming button of a destructive action, usually inside a Modal.

When not to use:

- To go to another page inside running text: use a link (`.sr-link`).
- For a toolbar action that fits an icon: use IconButton.
- For on/off settings: use Toggle.

## ViewComponent

`Sr::ButtonComponent`

| Param | Values | Default |
| --- | --- | --- |
| `variant:` | `:primary`, `:secondary`, `:quiet`, `:ghost`, `:danger` | `:primary` |
| `type:` | `:button`, `:submit`, `:reset` | `:button` |
| `href:` | URL. Renders an `<a>` instead of a `<button>` | `nil` |
| `icon:` | Lucide icon name, rendered before the label | `nil` |
| `block:` | `true` adds `.sr-btn--block` (full width) | `false` |
| `disabled:` | `true` sets `disabled` (button) or `aria-disabled="true"` (link) | `false` |
| `busy:` | `true` sets `aria-busy="true"` and `disabled` | `false` |
| `**html_options` | Passed to the root element (data attributes, `form:`) | |

Content: the label. No slots.

## Markup

```erb
<%= render Sr::ButtonComponent.new(icon: "upload", type: :submit) { "Upload books" } %>
```

```html
<button type="submit" class="sr-btn">
  <svg class="sr-icon" viewBox="0 0 24 24" aria-hidden="true">...</svg>Upload books
</button>
<button type="button" class="sr-btn sr-btn--secondary">Add to collection</button>
<a class="sr-btn sr-btn--quiet" href="/books/42/edit">Edit metadata</a>
<button type="button" class="sr-btn sr-btn--danger">Delete 3 books</button>
<button type="submit" class="sr-btn" disabled aria-busy="true">Importing</button>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Accent fill, `on-accent` text (primary); ink outline (secondary); `sunk` fill (quiet); transparent (ghost); `danger` fill (danger) | `.sr-btn`, `.sr-btn--*` |
| Hover | Primary to `accent-hover`; secondary and ghost get `sunk`; quiet moves to `raised` with `elevation-sm`; danger darkens 10% | `:hover` |
| Focus | 3px `focus` outline, 3px offset | `:focus-visible` (from `.sr-app`) |
| Active | Scales to 0.97 for `duration-fast`; none under reduced motion | `:active` |
| Disabled | `sunk` fill, `ink-subtle` text, no border, not-allowed cursor | `disabled` or `aria-disabled="true"` |
| Loading | Disabled look plus a 16px spinner before the label; the label names the running action ("Importing") | `aria-busy="true"` (keep `disabled` too) |
| Error | Not a button state. Errors go to the field or a Toast | |

## Stimulus and Turbo

- No controller. A submit button inside a Turbo form is disabled by Turbo during the request; add `data-turbo-submits-with="Importing"` to swap the label.
- Turbo puts `aria-busy` on the `<form>`, not the button, so the spinner does not show on its own. Either set `aria-busy` on the submitter from a `turbo:submit-start` listener, or extend the CSS selector (see the components.css notes).
- Destructive buttons open a Modal; do not rely on the browser `confirm()` from `data-turbo-confirm` unless `Turbo.config.forms.confirm` is wired to the Modal.
- `button_to` for actions that change data (POST, PATCH, DELETE), never a GET link.

## Accessibility

- Real `<button>` for actions, `<a href>` for navigation. Never a `div` with a click handler.
- Minimum 44px high; the label is the accessible name. Icons are `aria-hidden="true"`.
- A disabled link uses `aria-disabled="true"` and no `href`.
- While busy, keep the label meaningful; screen readers get the new label through the button text.
- Labels name the action, in sentence case, without a trailing period.

## Don't

- Don't put two primary buttons side by side.
- Don't write "Submit", "OK" or "Yes": say what happens ("Delete 3 books").
- Don't use `danger` for anything but the button that confirms a destructive action; the menu item that opens the dialog uses `.sr-menu__item--danger`.
- Don't toggle classes for states: use `disabled`, `aria-disabled`, `aria-busy`.
