# SegmentedControl

A pill-shaped track of buttons where one is pressed: a short set of values that apply at once (reading status on the book page, later grid or list view).

## When to use

- Two to four mutually exclusive values that act immediately and stay visible.
- Not for navigation between views (Tabs) and not for a value submitted with a form (Select, RadioCard).

## Markup

```html
<div class="sr-segmented" role="group" aria-label="Reading status">
  <button type="button" class="sr-segmented__item" aria-pressed="false">To read</button>
  <button type="button" class="sr-segmented__item" aria-pressed="true">Reading</button>
  <button type="button" class="sr-segmented__item" aria-pressed="false">Read</button>
</div>
```

Used through `Sr::ReadStatusControlComponent` (each item is a `button_to` inside `display: contents` forms).

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | Transparent pill, `ink-muted` label, 44px tall | `.sr-segmented__item` |
| Hover | Label to `ink` | `:hover` |
| Focus | 3px `focus` ring | `:focus-visible` |
| Pressed | `raised` pill, `ink` label, `elevation-sm` | `aria-pressed="true"` |
| Disabled | Not defined | |

## Accessibility

- The group has an accessible name; the current value is carried by `aria-pressed`, and the label is the text itself (never color alone).
- Tab moves between buttons, Enter and Space press.
- Wraps on narrow screens instead of scrolling.

## Don't

- Don't use it for navigation; use Tabs.
- Don't put icons only, without text.
