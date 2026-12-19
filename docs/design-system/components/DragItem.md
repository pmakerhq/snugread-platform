# DragItem

A reading list entry that can be reordered by dragging its handle or with Move up and Move down buttons.

## When to use

- Ordered reading lists, and the volume order of a series when the user corrects it.
- Not for unordered collections (use ListRow) and not for sorting a whole library (use a sort menu).

## ViewComponent

`Sr::DragItemComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `item:` | `ReadingListItem` | Required. Position and book. |
| `position:` | Integer | 1-based. |
| `total:` | Integer | For "2 of 3" and to disable Move up on the first item and Move down on the last. |
| `move_path:` | String | `PATCH` target for both the drag and the buttons. |

Slots: `actions` (optional) for a remove button or menu after the move buttons.

## Markup

```erb
<ol aria-label="Winter by the fire"
    data-controller="sortable"
    data-sortable-handle-value=".sr-drag__handle"
    data-sortable-resource-name-value="reading_list_item"
    data-sortable-param-name-value="position">
  <li class="sr-drag" data-sortable-update-url="<%= move_path %>">
    <button class="sr-drag__handle" type="button" aria-label="Drag to reorder Moby-Dick" aria-describedby="reorder-hint">...</button>
    <span class="sr-row__thumb" style="background:var(--cover-2)" aria-hidden="true"></span>
    <span class="sr-row__main"><span class="sr-row__title">Moby-Dick</span><span class="sr-row__meta">Herman Melville</span></span>
    <span>
      <span class="sr-drag__pos">2 of 3</span>
      <%= button_to move_path(direction: :up), method: :patch, class: "sr-icon-btn", aria: { label: "Move Moby-Dick up" } do %>...<% end %>
      <%= button_to move_path(direction: :down), method: :patch, class: "sr-icon-btn", aria: { label: "Move Moby-Dick down" } do %>...<% end %>
    </span>
  </li>
</ol>
<p id="reorder-hint" class="sr-sr-only">Drag with a pointer, or use the Move up and Move down buttons.</p>
<p aria-live="polite" id="reorder-status"></p>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Bordered card row on `surface`, grab handle in `ink-muted` | `.sr-drag` |
| Hover | Handle turns `ink` on `sunk` | `.sr-drag__handle:hover` |
| Focus | Ring on the handle or a move button | `:focus-visible` |
| Active (dragging) | The item lifts: `elevation-lg`, `accent` border, -1 degree tilt | `.sortable-chosen` (SortableJS), see report for `.sortable-drag` |
| Ghost | The slot where it will land: `accent-soft` fill with a dashed `accent` border, content hidden | `.sortable-ghost` |
| Disabled | Move up on the first item and Move down on the last are `disabled` | `disabled` |
| Loading | While the PATCH is in flight the list keeps the new order; nothing spins | n/a |
| Error | Server refuses: Turbo Stream replaces the list in its saved order and shows a danger toast | Turbo Stream |

## Stimulus and Turbo

- Pointer reordering: `@stimulus-components/sortable` (SortableJS). It sends `PATCH` with `reading_list_item[position]` through `@rails/request.js` on drop. Positions are kept with `acts_as_list` on the model.
- Keyboard and no-JS reordering: the Move up and Move down buttons are plain `button_to` forms. The controller responds with a Turbo Stream that replaces the `<ol>` and updates the `aria-live` status ("Moved Moby-Dick to position 3 of 3"), then focus returns to the same button.
- Alt+ArrowUp and Alt+ArrowDown on a focused handle click the matching button (a 10 line `reorder-keys` controller, the only custom code).

## Accessibility

- Dragging is never the only way: every item has Move up and Move down buttons (44px).
- Each handle and button names the book. Position is visible ("2 of 3") and announced after each move through the polite live region.
- `aria-grabbed` is deprecated; don't rely on it for announcements.
- Reduced motion: no tilt or slide animation, the order still updates.

## Don't

- Don't make the whole row draggable; only the handle starts a drag, so text stays selectable and scrolling on phones still works.
- Don't hide Move up and Move down behind a menu.
- Don't save the order with a separate "Save" button; each move is saved.
