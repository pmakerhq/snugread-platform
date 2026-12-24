# BottomSheet

A native `<dialog>` docked to the bottom edge on phones, a panel under the toolbar from 640px, for quick settings that change the page behind them.

## When to use

- Reader display settings (theme, font, size, margins), opened from a toolbar icon button.
- The Tools of the reader: see [ReaderTools](ReaderTools.md).
- Page layout of a comic, with `sr-sheet--clear`: no scrim, because each choice is judged on the page behind it.

When not to use:

- Confirmations and short forms that need a decision: use Modal.
- A long list to navigate: use Drawer.

## Markup

```html
<dialog class="sr-sheet" aria-labelledby="settings-title" data-dialog-target="dialog" data-action="click->dialog#backdropClose">
  <div class="sr-sheet__head">
    <h2 class="sr-h3" id="settings-title">Display settings</h2>
    <button type="button" class="sr-icon-btn" aria-label="Close display settings" data-action="dialog#close">...</button>
  </div>
  <div class="sr-sheet__body">
    <fieldset class="sr-sheet__group">...</fieldset>
  </div>
</dialog>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Closed | Not displayed | no `open` |
| Open | `surface` panel, `elevation-lg`, `radius-xl` on the top corners; rises from the bottom in `duration-slow` (phones), rises 8px (from 640px); `scrim` backdrop | `[open]`, `::backdrop` |
| Closing | Slides down (phones) or fades (from 640px) in `duration-base` | `[closing]` (set by the `dialog` controller) |
| Reduced motion | No animation | `prefers-reduced-motion` |

## Accessibility

- `showModal()` traps focus, makes the page inert, closes on Escape and returns focus to the opener. In the reader the focus goes to the page instead (ReaderTools).
- Height is capped at 85dvh (the room under the toolbar from 640px, for a phone held sideways) and the body scrolls; the bottom safe-area inset is respected.
- Controls inside follow their own cards (SegmentedControl, IconButton); every target is at least 44px.

## Don't

- Don't use it for destructive confirmations (Modal) or to stack a second dialog on top.
