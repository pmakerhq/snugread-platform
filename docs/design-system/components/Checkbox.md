# Checkbox

A native checkbox with a custom 22px box and its label in one 44px-high click target, for independent yes/no choices and multi-selection.

## When to use

- Options submitted with a form: "Include subfolders", "Detect duplicates on import".
- Picking several items from a list: formats to import, books in bulk selection (with indeterminate "Select all").

When not to use:

- A setting that applies immediately without a Save button: use Toggle.
- One choice out of several exclusive ones: use Select or radio buttons.

## ViewComponent

`Sr::CheckboxComponent`

| Param | Values | Default |
| --- | --- | --- |
| `form:` + `attribute:` | Form-bound checkbox (hidden `0` field included by Rails) | |
| `name:` + `value:` | Unbound checkbox, for collection checkboxes | |
| `label:` | Visible label (required) | |
| `checked:` | `true`, `false` | from the model |
| `indeterminate:` | `true` sets the DOM property on connect (no HTML attribute exists) | `false` |
| `disabled:` | `true` | `false` |
| `help:` | Help text under the label | `nil` |

Groups: `Sr::CheckboxGroupComponent.new(legend:)` renders `<fieldset>` and `<legend class="sr-label">`, with `with_checkbox(**)` slots.

## Markup

```erb
<%= render Sr::CheckboxComponent.new(form: f, attribute: :detect_duplicates, label: "Detect duplicates on import") %>
```

```html
<fieldset>
  <legend class="sr-label">Formats to import</legend>
  <label class="sr-check"><input type="checkbox" name="formats[]" value="epub" checked>EPUB</label>
  <label class="sr-check"><input type="checkbox" name="formats[]" value="pdf">PDF</label>
</fieldset>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | 22px box, 2px `line-strong` border, `surface` fill | `.sr-check input` |
| Hover | Border goes to `ink-muted` | `:hover` |
| Focus | 3px `focus` ring around the box, 3px offset | `:focus-visible` |
| Active | Native press, no extra style | |
| Disabled | `sunk` box, `line` border, label in `ink-subtle`. A checked disabled box keeps its mark in `ink-subtle` | `disabled` |
| Loading | Not applicable | |
| Error | Not defined; show `.sr-field-error` under the group and set `aria-invalid` on the inputs | |
| Checked | `accent` fill, `on-accent` check mark | `:checked` |
| Indeterminate | `accent` fill, horizontal bar | `indeterminate` DOM property |

## Stimulus and Turbo

- "Select all" with indeterminate: `checkbox-select-all` from stimulus-components; it sets `indeterminate` and `checked` on the parent box as children change.
- Bulk selection in the library grid reveals a bulk action bar; the bar listens to the same controller's change events. Submitting goes through a form with `name="book_ids[]"`, the response is a Turbo Stream.

- Range selection (`bulk-selection`): Shift+click on a checkbox or a cover ticks every book from the last one ticked. Shift+Up and Shift+Down on a checkbox grow or shrink the range by one visual row. An `.sr-help` hint next to "Select all" says so, on devices with a fine pointer only.

## Accessibility

- The `<label>` wraps the input: one click target, 44px high, name from the label text.
- Groups use `<fieldset>` and `<legend>`.
- Indeterminate is announced as "mixed" by screen readers; keep the label explicit ("Select all 24 books").
- Space toggles; Tab moves between boxes.

## Don't

- Don't use a checkbox for a setting that saves on change: that is a Toggle.
- Don't hide the native input with `display: none`; the CSS uses `appearance: none` so it stays focusable.
- Don't phrase labels as negatives ("Don't skip duplicates").
