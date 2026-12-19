# Skeleton

Quiet placeholder blocks in the shape of the content that is about to appear: cover grids, rows and text lines.

## When to use

- Lazy Turbo Frames (home shelves, the library grid page, search results) for the first render, when content takes more than about 300ms.
- Shape must match what replaces it: covers for grids, thumb plus lines for lists.
- Not for actions in progress (use a busy button or progress bar) and not for uploads (use UploadItem states). Not for page-to-page navigation; Turbo Drive's progress bar covers that.

## ViewComponent

`Sr::SkeletonComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `variant:` | `:cover_grid`, `:list`, `:lines` | Shape to draw. |
| `count:` | Integer, default 6 (grid), 3 (list), 3 (lines) | Number of items. |
| `label:` | String, default "Loading books" | Announced once through `role="status"`. |

No slots.

## Markup

```erb
<%= turbo_frame_tag "library_grid", src: books_path(page: 1), loading: :lazy do %>
  <div aria-busy="true">
    <span class="sr-sr-only" role="status">Loading books</span>
    <div>
      <span class="sr-skel sr-skel--cover"></span>
      <span class="sr-skel sr-skel--line" style="width:85%"></span>
      <span class="sr-skel sr-skel--line" style="width:55%"></span>
    </div>
    ...
  </div>
<% end %>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `sunk` blocks breathing (opacity 1 to 0.55, 1.6s) | `.sr-skel` |
| Hover | None; skeletons are not interactive | n/a |
| Focus | None; nothing inside is focusable | n/a |
| Active | n/a | n/a |
| Disabled | n/a | n/a |
| Loading | This is the loading state; container has `aria-busy="true"` | Turbo Frame (Turbo sets `aria-busy` on the frame) |
| Error | The frame swaps to an ErrorState banner with "Try again" | `turbo:frame-missing` / failed fetch |
| Reduced motion | Blocks stay still | `prefers-reduced-motion` |

## Stimulus and Turbo

- No controller. The skeleton is the inner content of a `turbo_frame_tag ... loading: :lazy`; Turbo replaces it when the response arrives.
- For streamed sections, render the skeleton and let the job's `broadcast_replace_to` swap it.

## Accessibility

- One `role="status"` message per region ("Loading books"), not one per block.
- `aria-busy="true"` on the container while loading; Turbo removes it.
- Blocks have no text and no focusable elements.

## Don't

- Don't show skeletons for under 300ms responses; a flash is worse than a pause.
- Don't shimmer with gradients; the breathing opacity is the only motion.
- Don't use skeletons for buttons or form fields.
