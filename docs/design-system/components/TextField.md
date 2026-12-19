# TextField

A labelled single-line input or multi-line textarea with optional help text and an inline error message.

## When to use

- Any free-text value: library name, folder path, book title, author, description, search inside a form.
- `multiline: true` for descriptions and notes.

When not to use:

- Fixed choices: use Select (up to about 12 options) or Checkbox groups.
- Library search in the header: use SearchField.

## ViewComponent

`Sr::TextFieldComponent`

| Param | Values | Default |
| --- | --- | --- |
| `form:` | The `FormBuilder` (required) | |
| `attribute:` | Model attribute (required) | |
| `label:` | Visible label text | `human_attribute_name` |
| `type:` | `:text`, `:email`, `:password`, `:url`, `:number`, `:search` | `:text` |
| `multiline:` | `true` renders `<textarea class="sr-textarea">` | `false` |
| `rows:` | Textarea rows | `4` |
| `help:` | Help text under the control | `nil` |
| `placeholder:` | Example value, never a label | `nil` |
| `required:`, `disabled:`, `autocomplete:` | Passed to the control | |
| `mono:` | `true` sets `font-family: var(--font-mono)` (paths, checksums, tokens) | `false` |

Errors come from `form.object.errors[attribute]`; the first message is shown. No slots.

## Markup

```erb
<%= render Sr::TextFieldComponent.new(form: f, attribute: :path, label: "Folder path", mono: true) %>
```

```html
<div class="sr-field">
  <label class="sr-label" for="library_path">Folder path</label>
  <input class="sr-input" id="library_path" name="library[path]" type="text"
         value="/books/classcs" aria-invalid="true" aria-describedby="library_path_error">
  <p class="sr-field-error" id="library_path_error">
    <svg class="sr-icon sr-icon--sm" viewBox="0 0 24 24" aria-hidden="true">...</svg>
    This folder doesn't exist. Check the path or mount it as a Docker volume.
  </p>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `surface` fill, 2px `line-strong` border, 44px high (textarea 96px) | `.sr-input`, `.sr-textarea` |
| Hover | Border to `ink-muted` | `:hover` |
| Focus | Border and 3px outline in `focus`, 1px offset | `:focus-visible` |
| Active | Same as focus | |
| Disabled | `sunk` fill, `ink-subtle` text, `line` border | `disabled` |
| Loading | Not applicable | |
| Error | `danger` border, `danger-soft` fill, message with icon below in `danger` | `aria-invalid="true"` plus `.sr-field-error` |
| Read-only | Keep the default look; add help text saying why | `readonly` |

## Stimulus and Turbo

- Validation is server side. The form posts, the controller re-renders with `status: :unprocessable_entity`, Turbo swaps the form; no client validation framework.
- Set `ActionView::Base.field_error_proc = ->(html, _) { html }` so Rails does not wrap fields in `div.field_with_errors`; the component reads the errors itself.
- Optional, from stimulus-components: `textarea-autogrow` for descriptions, `password-visibility` for password fields, `character-counter` when a limit exists.

## Accessibility

- Visible `<label for>` always; placeholder is an example, not a label.
- `aria-describedby` points at the help and the error ids (both when present).
- On submit with errors, the first invalid field gets focus (`autofocus` on re-render) and an error summary is announced through `role="alert"` when there is more than one error.
- Error text says what happened and what to do, with an icon, never color alone.
- Font size 16px keeps iOS from zooming on focus.

## Don't

- Don't use the placeholder as the label.
- Don't show an error before the user submits.
- Don't write "Invalid value": name the problem and the fix.
