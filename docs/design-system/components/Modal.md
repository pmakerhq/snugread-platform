# Modal

A centered native `<dialog>` with a Young Serif title, a close button, a body and a right-aligned footer of buttons, over a `scrim` backdrop.

## When to use

- Confirming a destructive or irreversible action: delete books, remove a library, revoke an API token.
- Short focused forms that belong to the current page: new collection, rename series, add to reading list.

When not to use:

- Long forms or anything with its own URL (edit metadata, settings): use a page.
- Information that does not need a decision: use a Toast or a banner.

## ViewComponent

`Sr::ModalComponent`

| Param | Values | Default |
| --- | --- | --- |
| `title:` | Heading text (required) | |
| `id:` | Dialog id | generated |
| `dismissible:` | `false` removes the close button and ignores backdrop clicks (Escape still closes) | `true` |
| `open:` | `true` opens with `showModal()` on connect (for modals rendered by Turbo) | `false` |

Slots:

- Content: the body.
- `with_footer`: buttons, primary or danger last.

## Markup

```erb
<%= render Sr::ModalComponent.new(title: "Delete 3 books", open: true) do |m| %>
  <p>Moby-Dick, Middlemarch and Germinal are removed from Classics and their files are deleted.</p>
  <% m.with_footer do %>
    <%= render Sr::ButtonComponent.new(variant: :secondary, data: { action: "dialog#close" }) { "Keep books" } %>
    <%= render Sr::ButtonComponent.new(variant: :danger, type: :submit, form: "delete-books") { "Delete 3 books" } %>
  <% end %>
<% end %>
```

```html
<dialog class="sr-modal" aria-labelledby="modal-title" data-controller="dialog">
  <div class="sr-modal__head">
    <h2 class="sr-h2" id="modal-title">Delete 3 books</h2>
    <button type="button" class="sr-icon-btn" aria-label="Close" data-action="dialog#close">...</button>
  </div>
  <div class="sr-modal__body">...</div>
  <div class="sr-modal__foot">...</div>
</dialog>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default (closed) | Not rendered | no `open` |
| Hover | Not applicable to the dialog; buttons inside have their own | |
| Focus | Focus moves into the dialog on open (first field, else the least destructive button) | `showModal()`, `autofocus` |
| Active | Not applicable | |
| Disabled | Not applicable | |
| Loading | The submit button is disabled and busy while Turbo submits | `disabled`, `aria-busy` |
| Error | The form inside re-renders with field errors (422) without closing | `aria-invalid` on fields |
| Open | `surface` panel, `radius-xl`, `elevation-lg`, rises 8px in `duration-slow`; backdrop `scrim` | `[open]`, `::backdrop` |

## Stimulus and Turbo

- `dialog` controller from stimulus-components: `showModal()`, close, close on backdrop click.
- Remote modals: the layout has an empty `<turbo-frame id="modal">`; links that open a modal target it (`data-turbo-frame="modal"`), the response renders `Sr::ModalComponent.new(open: true)`. On success the controller responds with a Turbo Stream that closes it (remove the frame content) and updates the page.
- Wire `Turbo.config.forms.confirm` to this component so `data-turbo-confirm` gets the same look instead of the browser dialog.

## Accessibility

- `showModal()` gives the top layer, `aria-modal`, inert background and Escape for free; do not reimplement focus trapping.
- `aria-labelledby` points at the title.
- In a destructive confirm, initial focus goes to the safe button ("Keep books").
- On close, focus returns to the element that opened it (native for `<dialog>`; the remote frame case needs the controller to remember the opener).
- Body copy says what will happen, with names and counts.

## Don't

- Don't stack a modal on a modal.
- Don't use "Are you sure?" as the title: name the action.
- Don't put the danger button first or make it the default focus.
