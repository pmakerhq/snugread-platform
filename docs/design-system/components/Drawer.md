# Drawer

A native `<dialog>` docked to the left edge, full height, for a list the reader needs next to the page: the table of contents in the reader.

## When to use

- A long navigational list opened from a toolbar icon button and closed after one choice (table of contents).

When not to use:

- Confirmations and short forms: use Modal.
- Settings on mobile: BottomSheet.

## Markup

```html
<dialog class="sr-drawer" aria-labelledby="toc-title" data-dialog-target="dialog" data-action="click->dialog#backdropClose">
  <div class="sr-drawer__head"><h2 class="sr-h3" id="toc-title">Contents</h2><button class="sr-icon-btn" aria-label="Close table of contents">...</button></div>
  <nav class="sr-drawer__body" aria-labelledby="toc-title">
    <ol class="sr-drawer__list"><li><button type="button" class="sr-drawer__item" aria-current="location">Chapter 1</button></li></ol>
  </nav>
</dialog>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Closed | Not displayed | no `open` |
| Open | `surface` panel, `elevation-lg`, slides in from the left in `duration-slow`; `scrim` backdrop | `[open]`, `::backdrop` |
| Closing | Slides out in `duration-base` | `[closing]` (set by the `dialog` controller) |
| Item hover | `hover` background | `:hover` |
| Current item | `accent-soft` background, `accent-ink` text, 600 weight | `aria-current="location"` |
| Reduced motion | No slide | `prefers-reduced-motion` |

## Accessibility

- `showModal()` traps focus, makes the page inert, closes on Escape and returns focus to the opener. In the reader the focus goes to the page instead (ReaderTools).
- Items are buttons of at least 44px; the current item is marked by `aria-current`, not by color alone (weight changes too).
- Nested entries are nested lists, indented 16px.

## Don't

- Don't use it for content that needs a decision: use Modal.
