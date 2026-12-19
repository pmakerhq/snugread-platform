# RadioCard

A bordered choice card with a native radio, a title with an optional icon, and a description, for choosing one option whose consequences need explaining.

## When to use

- Library type (managed or external) in the setup wizard and the library form.
- Language choice on the welcome step.
- Two to four exclusive options that need a sentence each.

When not to use:

- Many options or short labels: use Select.
- Several independent choices: use Checkbox.

## Markup

```html
<fieldset>
  <legend class="sr-label">Where do the books live?</legend>
  <div class="grid gap-4 sm:grid-cols-2">
    <label class="sr-radio-card">
      <input type="radio" name="library[kind]" value="managed" checked>
      <span class="sr-radio-card__title"><svg class="sr-icon" aria-hidden="true">...</svg>Managed library</span>
      <span class="sr-radio-card__body">You upload books in the browser.</span>
    </label>
    <label class="sr-radio-card">
      <input type="radio" name="library[kind]" value="external">
      <span class="sr-radio-card__title">External folder</span>
      <span class="sr-radio-card__body">Use a folder already mounted into the container.<span class="sr-pill">Read-only</span></span>
    </label>
  </div>
</fieldset>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | 2px `line-strong` border, `surface` background | `.sr-radio-card` |
| Selected | `accent` border and `accent-soft` background | `input:checked` |
| Focus | 3px `focus` outline around the card | `input:focus-visible` |
| Disabled | `sunk` background, `ink-subtle` text, not-allowed cursor | `input:disabled` |

## Accessibility

- A real radio inside a `label` in a `fieldset` with a `legend`: the whole card is the 44px target, arrow keys move the choice.
- The selected card differs by border and background and by the checked radio, never color alone.

## Don't

- Don't use it for yes/no: use Toggle or Checkbox.
- Don't put links or buttons inside a card.
