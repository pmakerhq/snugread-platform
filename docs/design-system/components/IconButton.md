# IconButton

A round 44px button that shows only an icon, with its name in `aria-label` and in a Tooltip.

## When to use

- Compact repeated actions: book card menus, reader toolbar, dismiss buttons in Toasts and Modals.
- Two-state toolbar actions (bookmark, favorite) with `aria-pressed`.
- `filled` for the single most important floating action on a screen, for example "Add books" on mobile.

When not to use:

- When there is room for a label, or the icon is not obvious (merge, sync settings): use Button with an icon.
- For on/off settings that persist on a form: use Toggle.

## ViewComponent

`Sr::IconButtonComponent`

| Param | Values | Default |
| --- | --- | --- |
| `icon:` | Lucide icon name (required) | |
| `label:` | Accessible name, also the tooltip text (required) | |
| `variant:` | `:default`, `:filled` | `:default` |
| `pressed:` | `nil` (plain action), `true`, `false` (renders `aria-pressed`) | `nil` |
| `href:` | Renders an `<a>` | `nil` |
| `disabled:` | `true` sets `disabled` | `false` |
| `tooltip:` | `false` skips the Tooltip (for a Close button inside a dialog header, for instance) | `true` |
| `**html_options` | Passed to the root | |

No content, no slots.

## Markup

```erb
<%= render Sr::IconButtonComponent.new(icon: "bookmark", label: "Bookmark this page", pressed: true) %>
```

```html
<button type="button" class="sr-icon-btn" aria-label="More actions">
  <svg class="sr-icon" viewBox="0 0 24 24" aria-hidden="true">...</svg>
</button>
<button type="button" class="sr-icon-btn sr-icon-btn--filled" aria-label="Add books">...</button>
<button type="button" class="sr-icon-btn" aria-pressed="true" aria-label="Favorite">...</button>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Transparent, `ink` icon; filled: `accent` fill, `on-accent` icon | `.sr-icon-btn`, `--filled` |
| Hover | `sunk` background; filled goes to `accent-hover` | `:hover` |
| Focus | 3px `focus` ring, 3px offset, round | `:focus-visible` |
| Active | No visual change of its own | `:active` |
| Disabled | `ink-subtle` icon, no background, not-allowed cursor | `disabled` |
| Loading | Not supported: swap the icon for a spinner only through a Turbo Stream replace if ever needed | |
| Error | Not applicable | |
| Pressed | `accent-soft` background, `accent-ink` icon | `aria-pressed="true"` |

## Stimulus and Turbo

- Pressed toggles that save (bookmark, favorite) are forms: `button_to` with `aria-pressed`, and the response is a Turbo Stream that replaces the button with the new state. No client-side state.
- Pure client toggles (show the reader's table of contents) use a small controller that flips `aria-pressed` and the target's `hidden`.
- Tooltip comes from the Tooltip component's controller.

## Accessibility

- `aria-label` is required; the component raises if it is missing.
- The label stays the same when pressed ("Favorite", not "Unfavorite"); `aria-pressed` carries the state.
- 44 by 44px target in every variant.
- Group related icon buttons in `role="toolbar"` with an `aria-label`, arrow keys move between them.

## Don't

- Don't ship an icon button without `aria-label` and tooltip.
- Don't use an icon whose meaning is a guess; give it a label instead.
- Don't use more than one `filled` icon button on a screen.
