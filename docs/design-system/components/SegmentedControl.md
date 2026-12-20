# SegmentedControl

A pill-shaped track where one segment is current: a short set of values that apply at once (reading status on the book page, reader display settings, later grid or list view).

## When to use

- Two to four mutually exclusive values that act immediately and stay visible.
- Not for navigation between views (Tabs) and not for a value submitted with a form (Select, RadioCard). The radio variant below is the exception: settings that save on change.

## Markup

Buttons (`aria-pressed`), for actions that post at once:

```html
<div class="sr-segmented" role="group" aria-label="Reading status">
  <button type="button" class="sr-segmented__item" aria-pressed="false">To read</button>
  <button type="button" class="sr-segmented__item" aria-pressed="true">Reading</button>
  <button type="button" class="sr-segmented__item" aria-pressed="false">Read</button>
</div>
```

Used through `Sr::ReadStatusControlComponent` (each item is a `button_to` inside `display: contents` forms).

Radio variant `sr-segmented--radio`: a real radio group, one native radio per label, for settings that apply on change without a Save button (reader display settings). The items fill the width and wrap when the labels do not fit.

```html
<fieldset class="sr-sheet__group">
  <legend class="sr-label">Theme</legend>
  <div class="sr-segmented sr-segmented--radio">
    <label class="sr-segmented__item"><input type="radio" name="reader_settings[theme]" value="light">Light</label>
    <label class="sr-segmented__item"><input type="radio" name="reader_settings[theme]" value="dark" checked>Dark</label>
  </div>
</fieldset>
```

Grid modifier `sr-segmented--grid`, with the radio variant, for four options whose labels do not fit on one row (reader font): two even columns, a `radius-lg` track and `radius-md` items, labels wrap inside their item instead of the track wrapping unevenly.

```html
<div class="sr-segmented sr-segmented--radio sr-segmented--grid">...</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `sunk` track, `ink-muted` label, 44px tall | `.sr-segmented__item` |
| Hover | Label to `ink` | `:hover` |
| Focus | 3px `focus` ring | `:focus-visible` (radio: `input:focus-visible`) |
| Pressed or selected | `raised` pill, `ink` label, `elevation-sm` | `aria-pressed="true"` (radio: `input:checked`) |
| Disabled | `ink-subtle` label, not-allowed cursor | radio: `input:disabled` |

## Accessibility

- The group has an accessible name (`aria-label`, or the `legend` of the fieldset); the current value is carried by `aria-pressed` or the checked radio, and the label is the text itself (never color alone).
- Buttons: Tab moves between them, Enter and Space press. Radios: arrow keys move the choice.
- Wraps on narrow screens instead of scrolling.

## Don't

- Don't use it for navigation; use Tabs.
- Don't put icons only, without text.
- Don't toggle classes from JavaScript: the state is the native attribute.
