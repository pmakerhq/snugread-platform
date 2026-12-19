# StatChart

Headline figures (`.sr-stat`) and a server-rendered bar chart (`.sr-chart`) for the reading statistics page. Added for the Stats screen; no chart library.

## When to use

- A handful of totals above one bar chart of time per bucket (day, month or year).

When not to use:

- Dense or interactive charts: out of scope for V1.

## ViewComponents

`Stats::TileComponent(label:, value:, icon:)` renders one `<div class="sr-stat">` with a `dt` (icon + label) and a `dd` (value in the display face, tabular numbers). Put tiles inside a `<dl>`.

`Stats::BarChartComponent(buckets:, granularity:, label:)` renders `<figure class="sr-chart">`:

- an `<svg role="img">` with one `<rect class="sr-chart__bar">` per bucket and a `<title>` on each ("Dec 3: 45 min");
- the last bucket (today, this month) uses `sr-chart__bar--current` (accent), the others `line-strong`;
- an axis line with first label, peak value and last label;
- a visually hidden `<table>` with the same numbers as the text alternative.

## Accessibility

- Figures and bars are never color alone: every bar has a title and a table row, the peak is written out.
- Bar contrast: `line-strong` and `accent` on `surface` reach 3:1 in light, dark and sepia (graphics).
- Nothing animates.

## Don't

- Don't add tooltips or legends that only appear on hover.
- Don't draw text inside the SVG (it is stretched with the bars).
