# FilterRow

One condition of a saved filter or smart shelf: field, operator, value and a remove button, on a sunk well.

## When to use

- Building or editing a saved filter ("Format is EPUB and Author contains Dumas") or a built-in smart shelf.
- Rows stack vertically, joined by a `.sr-filter__join` word ("and" or "or", from the filter's match mode), with an "Add condition" button under the last row.
- Not for the quick search box (use SearchField) or for one-click facets on the library page (use Tabs or StatusPill toggles). Not for metadata editing forms.

## ViewComponent

`Sr::FilterRowComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `form:` | a `FormBuilder` from `fields_for :conditions` | Required. Names inputs `filter[conditions_attributes][n][...]`. |
| `index:` | Integer | Used in labels: "Condition 2", "Remove condition 2". |
| `field:` | `:title`, `:author`, `:series`, `:format`, `:read_status`, `:language`, `:added`, `:library`, `:subject` | Drives the operator list and the value control. |
| `error:` | String or `nil` | Message under the row, sets `aria-invalid` on the value. |

Slots: `value` (optional) to replace the default value control (a `.sr-select` for enums such as format and read status, `type="date"` for dates, `.sr-input` for text).

The list wrapper `Sr::FilterBuilderComponent(match: :all | :any)` renders the rows, the join words and the "Add condition" button.

## Markup

```erb
<div class="sr-filter" role="group" aria-label="Condition 1">
  <%= f.select :field, field_options, {}, class: "sr-select", aria: { label: "Field" } %>
  <%= f.select :operator, operator_options, {}, class: "sr-select", aria: { label: "Operator" } %>
  <%= f.text_field :value, class: "sr-input", aria: { label: "Value" } %>
  <button class="sr-icon-btn" type="button" aria-label="Remove condition 1"
          data-action="rails-nested-form#remove"><svg class="sr-icon">...</svg></button>
  <%= f.hidden_field :_destroy %>
</div>
<span class="sr-filter__join">and</span>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Three controls on a `sunk` well, radius `lg` | `.sr-filter` |
| Hover | Control border goes from `line-strong` to `ink-muted`; remove button gets a background | `:hover` on `.sr-input`, `.sr-select`, `.sr-icon-btn` |
| Focus | Control border and 3px ring in `focus` | `:focus-visible` |
| Active | Remove button has no press effect; the row disappears | n/a |
| Disabled | Controls on `sunk`, text `ink-subtle` (filter is a read-only built-in shelf) | `disabled` on each control |
| Loading | Operator and value swap while the field changes; the row keeps its height | Turbo Frame `aria-busy="true"` (set by Turbo) |
| Error | Value on `danger-soft` with a `danger` border, message with icon under the row | `aria-invalid="true"` + `aria-describedby` to `.sr-field-error` |
| Stacked (narrow) | Under 640px: field and remove on line 1, operator and value below | `@media (max-width: 640px)` in `.sr-filter` |

## Stimulus and Turbo

- Add and remove rows with `@stimulus-components/rails-nested-form` (`<template>` with a `NEW_RECORD` row, `_destroy` hidden field). No custom controller.
- Changing the field re-renders the operator and value for that row: wrap the row in a `turbo_frame_tag dom_id(condition)` and submit a GET to `filters/condition?field=...` with `@stimulus-components/auto-submit` on the field select only.
- The result count beside the Save button updates through a Turbo Frame on the preview URL; no JavaScript counting.

## Accessibility

- Each row is `role="group"` labelled "Condition n". Each control has an accessible name ("Field", "Operator", "Value"); use `aria-label` or an `.sr-sr-only` `<label>`.
- The join word is real text, so it is read between groups.
- Remove buttons name their row: "Remove condition 2". After removal, move focus to the next row's field, or to "Add condition" if it was the last row.
- After "Add condition", focus the new row's field select.
- Errors: `aria-invalid` plus `aria-describedby`, message with an icon, never color alone.

## Don't

- Don't build the operator or value controls in JavaScript; the server renders them per field.
- Don't use placeholder text as the only label.
- Don't mix "and" and "or" inside one filter; the match mode is set once for the whole filter.
- Don't hide the remove button until hover; touch users never see it.
