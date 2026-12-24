# Progress

A rounded bar or a 48px ring filled with the accent color, with the value written next to it, for reading progress and running jobs.

## When to use

- Bar: reading progress on a book page or row, import and analysis jobs (`thin` in dense places).
- Ring: compact reading progress on cards and in the "Continue reading" band, goal progress in Stats.

When not to use:

- Unknown duration with no count: a busy Button or a skeleton (no indeterminate bar exists yet, see notes).
- Progress on a cover in the grid: `.sr-book__bar`.

## ViewComponent

`Sr::ProgressComponent` (bar) and `Sr::ProgressRingComponent` (ring)

| Param | Values | Default |
| --- | --- | --- |
| `value:` | 0 to `max` (required) | |
| `max:` | Total | `100` |
| `label:` | Accessible name ("Reading progress, Les Misérables") (required) | |
| `value_text:` | Visible value ("42%", "38 of 120") | percentage |
| `size:` | Bar: `:default` (10px), `:thin` (6px). Ring: 48px only | `:default` |

Ring geometry: viewBox 48, `r="21"`, circumference 131.95; the component computes `stroke-dashoffset = 131.95 * (1 - value / max)`. No slots.

## Markup

```erb
<%= render Sr::ProgressComponent.new(value: 42, label: "Reading progress, Les Misérables") %>
```

```html
<div class="sr-progress" role="progressbar" aria-label="Reading progress, Les Misérables"
     aria-valuenow="42" aria-valuemin="0" aria-valuemax="100">
  <div class="sr-progress__track"><div class="sr-progress__fill" style="width: 42%"></div></div>
  <span class="sr-progress__value">42%</span>
</div>

<div class="sr-ring" role="progressbar" aria-label="Reading progress, Middlemarch" aria-valuenow="68" aria-valuemin="0" aria-valuemax="100">
  <svg viewBox="0 0 48 48" aria-hidden="true">
    <circle class="sr-ring__track" cx="24" cy="24" r="21"/>
    <circle class="sr-ring__fill" cx="24" cy="24" r="21" stroke-dasharray="131.95" stroke-dashoffset="42.22"/>
  </svg>
  <span class="sr-ring__label">68%</span>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `sunk` track, `accent` fill, value in 14px 600 tabular numbers | `.sr-progress`, `.sr-ring` |
| Hover | None: not interactive | |
| Focus | None: not focusable | |
| Active | None | |
| Disabled | Not applicable | |
| Loading | The fill grows in `duration-base` (bar) or `duration-slow` (ring) on each update; instant under reduced motion | `width`, `stroke-dashoffset` |
| Error | The job failed: keep the bar at its last value and add a danger StatusPill or Toast | |
| Not started | Empty track, "0%" (or "Not started" text) | `aria-valuenow="0"` |
| Complete | Full fill; ring label reads "Done" | `aria-valuenow` = max |

## Stimulus and Turbo

- No controller. Import jobs update the bar with Turbo Streams from Solid Queue (`broadcast_replace_to` on the import, every few files, not every file) over Solid Cable.
- Reading progress is server rendered from the stored Readium locator; the reader updates its own bar locally.

- Page loading: Turbo Drive's own bar (`.turbo-progress-bar`, 3px at the top of the window, after 500 ms) takes the
  `accent` of the current theme. Its rule stays outside `@layer`, or Turbo's default blue wins. It moves without
  easing under reduced motion.

## Accessibility

- `role="progressbar"` with `aria-valuenow`, `aria-valuemin`, `aria-valuemax` and a label naming what progresses. Use `aria-valuetext` for counts ("38 of 120 books").
- The value is always written next to the bar; never color or length alone.
- Do not make each update a live announcement; announce the start and the end of a job through the polite live region.

## Don't

- Don't show a bar without its number.
- Don't animate a fake indeterminate bar by looping the fill.
- Don't use the ring larger than 48px or as a decoration.
