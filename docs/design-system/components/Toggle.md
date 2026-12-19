# Toggle

A `<button role="switch">` with a 52 by 32px track, a sliding knob, a label and a visible "On" or "Off" word, for settings that apply at once.

## When to use

- Settings that take effect immediately: "Sync progress across devices", "Show finished books", "Allow sign-ups".
- Instance and user preferences in Settings.

When not to use:

- Inside a form that needs a Save button: use Checkbox.
- To choose between two named options ("Grid" or "List"): use Tabs.

## ViewComponent

`Sr::ToggleComponent`

| Param | Values | Default |
| --- | --- | --- |
| `label:` | Visible label (required) | |
| `checked:` | `true`, `false` | `false` |
| `url:` | Endpoint that saves the value (PATCH). Without it, the toggle writes a hidden input | `nil` |
| `name:` | Param name for the hidden input or the PATCH body | |
| `disabled:` | `true` | `false` |
| `help:` | Help text under the row, linked with `aria-describedby` | `nil` |

No slots.

## Markup

```erb
<%= render Sr::ToggleComponent.new(label: "Sync progress across devices", checked: true,
      url: settings_path, name: "user[sync_progress]") %>
```

```html
<button type="button" class="sr-toggle" role="switch" aria-checked="true"
        data-controller="switch" data-action="switch#toggle">
  <span class="sr-toggle__track"></span>
  <span>Sync progress across devices</span>
  <span class="sr-toggle__state" aria-hidden="true">On</span>
</button>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default (off) | `line-strong` track, knob left, state word "Off" | `aria-checked="false"` |
| Hover | Nothing defined yet (see notes) | `:hover` |
| Focus | 3px `focus` outline around the whole row (rectangular) | `:focus-visible` |
| Active | Knob slides in `duration-fast` | |
| Disabled | Label `ink-subtle`, track `sunk`; knob position and word still show the value | `disabled` |
| Loading | While the PATCH runs, set `aria-busy="true"` and keep the new position; no spinner | `aria-busy` |
| Error | Revert `aria-checked` and show an error Toast | |
| On | `accent` track, knob right, word "On" | `aria-checked="true"` |

## Stimulus and Turbo

- A small `switch` controller (about 15 lines): flips `aria-checked`, updates `.sr-toggle__state`, then either sets a hidden input or sends a PATCH with `@rails/request.js` (`FetchRequest`, Rails' own helper). The server can answer with a Turbo Stream (a Toast, a refreshed section).
- tailwindcss-stimulus-components' `toggle` controller swaps classes, which this system avoids; do not use it here.

## Accessibility

- `role="switch"` and `aria-checked`; Space and Enter toggle (native button behavior).
- The state word is `aria-hidden` because the role already announces on or off; it is for sighted users, so the state never relies on color.
- The label is the accessible name. Do not change it with the state.

## Don't

- Don't use a toggle where nothing happens until Save.
- Don't change the label with the state ("Enable sync" / "Disable sync").
- Don't drop the "On" / "Off" word.
