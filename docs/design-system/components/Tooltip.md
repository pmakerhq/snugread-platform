# Tooltip

A small dark label (light in dark theme) shown above an element on hover or keyboard focus, for naming icon buttons and revealing truncated text.

## When to use

- Every IconButton: the tooltip repeats its `aria-label`.
- Truncated titles in dense rows and cover grids: the full title.

When not to use:

- Information needed to complete a task (format rules, errors): put it in help text.
- Anything interactive (links, buttons): use a DropdownMenu or a popover panel.
- On touch-only surfaces as the only way to get the information.

## ViewComponent

`Sr::TooltipComponent`

| Param | Values | Default |
| --- | --- | --- |
| `text:` | Tooltip text, one short phrase (required) | |
| `placement:` | `:top`, `:bottom` | `:top` |
| `describes:` | `true` links it with `aria-describedby`; `false` leaves it `aria-hidden` (when the text equals the trigger's `aria-label`) | `false` |

Content: the trigger element. Used internally by `Sr::IconButtonComponent`.

## Markup

```erb
<%= render Sr::TooltipComponent.new(text: "Copy API token") do %>
  <%= render Sr::IconButtonComponent.new(icon: "copy", label: "Copy API token", tooltip: false) %>
<% end %>
```

```html
<span class="relative inline-flex" data-controller="tooltip"
      data-action="mouseenter->tooltip#show mouseleave->tooltip#hide focusin->tooltip#show focusout->tooltip#hide keydown.esc->tooltip#hide">
  <button type="button" class="sr-icon-btn" aria-label="Copy API token">...</button>
  <span class="sr-tooltip" role="tooltip" aria-hidden="true" hidden data-tooltip-target="tip">Copy API token</span>
</span>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default (hidden) | Not shown | `hidden` |
| Hover | Shown after 400ms on the trigger, hidden on leave | controller, `hidden` |
| Focus | Shown at once on keyboard focus of the trigger | controller on `focusin` |
| Active | Hidden when the trigger is pressed | |
| Disabled | Disabled buttons get no hover events; give them `aria-disabled` instead of `disabled` if the tooltip must explain why | |
| Loading | Not applicable | |
| Error | Not applicable | |
| Shown | `ink` background, `surface` text, 14px 600, `radius-sm`, max 240px wide, wraps | `.sr-tooltip` without `hidden` |

## Stimulus and Turbo

- A `tooltip` controller (about 20 lines): toggles `hidden` with a short show delay, hides on Escape, flips to bottom when there is no room above. No positioning library.
- When `popover="hint"` is broadly supported it can replace the `hidden` toggling; the CSS would then need a `[popover]` reset (see notes).
- Never use the `title` attribute in addition: it shows a second native tooltip.

## Accessibility

- WCAG 1.4.13: the tooltip is dismissible (Escape), hoverable (the pointer can move onto it without it vanishing; add a 100ms hide delay) and persistent while hovered or focused.
- Icon buttons already have the name in `aria-label`, so the tooltip is `aria-hidden`; for extra info, use `role="tooltip"` and `aria-describedby` on the trigger.
- 14px 600 text, AA contrast in all themes (inverted colors).

## Don't

- Don't put links or buttons in a tooltip.
- Don't write sentences: a few words.
- Don't rely on a tooltip on touch devices.
