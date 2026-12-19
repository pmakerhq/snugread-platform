# Select

A native `<select>` styled like TextField, with a drawn chevron, for picking one value from a short fixed list.

## When to use

- One value out of 3 to about 12: sort order, library, reading list, owner, reader theme.
- When the options do not need icons or descriptions.

When not to use:

- Two options that act immediately: Toggle or Tabs.
- Many options or options that need search (authors, series): use a SearchField-style combobox.
- Actions: use DropdownMenu.

## ViewComponent

`Sr::SelectComponent`

| Param | Values | Default |
| --- | --- | --- |
| `form:` | `FormBuilder` (required) | |
| `attribute:` | Model attribute (required) | |
| `choices:` | Anything `options_for_select` accepts | |
| `label:` | Visible label | `human_attribute_name` |
| `include_blank:` | `false` or the blank label ("Any library") | `false` |
| `help:` | Help text | `nil` |
| `disabled:`, `required:` | Passed to the control | |
| `auto_submit:` | `true` submits the form on change | `false` |

Errors from `form.object.errors[attribute]`. No slots.

## Markup

```erb
<%= render Sr::SelectComponent.new(form: f, attribute: :sort, label: "Sort by",
      choices: [["Title", "title"], ["Author", "author"], ["Date added", "added"]], auto_submit: true) %>
```

```html
<div class="sr-field">
  <label class="sr-label" for="sort">Sort by</label>
  <select class="sr-select" id="sort" name="sort">
    <option value="title">Title</option>
    <option value="added" selected>Date added</option>
  </select>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Like TextField, plus a chevron drawn 22px from the right, 44px right padding | `.sr-select` |
| Hover | Border to `ink-muted` | `:hover` |
| Focus | `focus` border and 3px outline, 1px offset | `:focus-visible` |
| Active | Native option list opens; styled by the OS | |
| Disabled | `sunk` fill, `ink-subtle` text. The chevron stays (`background-color` only) | `disabled` |
| Loading | Not applicable | |
| Error | `danger` border and `danger-soft` fill, message below. The chevron stays | `aria-invalid="true"` |

## Stimulus and Turbo

- Sort and filter selects submit on change with the `auto-submit` controller from stimulus-components; the form targets a Turbo Frame (`data-turbo-frame="books"`, `data-turbo-action="advance"`) so only the grid refreshes and the URL keeps the choice.
- Wrap the select in a `<noscript>` friendly form: a visible submit button inside `<noscript>` keeps it usable without JS.

## Accessibility

- Native `<select>`: keyboard, type-ahead and screen reader support come from the browser.
- Visible label always; `aria-describedby` for help and error.
- When it auto-submits, the result count update is announced from a polite live region ("1,284 books").

## Don't

- Don't rebuild a custom listbox to change the option list's look.
- Don't use a select for actions ("Delete", "Move"): use DropdownMenu.
- Don't auto-submit a select inside a form with other unsaved fields.
