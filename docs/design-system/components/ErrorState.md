# ErrorState

How SnugRead says something went wrong or needs attention: inline banners in four tones, and a full-page error with a retry.

## When to use

- Banner: a page-level message that stays until resolved: a rescan in progress (info), an import summary (success), a read-only library (warning), unreadable files (danger).
- Full-page: the page itself cannot load (500, 503, database locked, library folder unmounted).
- Not for transient confirmations (use Toast), not for one field (use the field error under the input), not for empty collections (use EmptyState).

## ViewComponent

`Sr::BannerComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `tone:` | `:info` (default), `:success`, `:warning`, `:danger` | Picks icon, `-soft` background and role. |
| `title:` | String | One line, the fact. |
| `dismissible:` | `false` (default), `true` | Adds a close icon button. |

Slots: `body` (text with at most one inline link), `action` (optional button).

`Sr::ErrorStateComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `status:` | `404`, `422`, `500`, `503` | Picks title and text. |
| `request_id:` | String | Shown in mono for bug reports. |
| `retry_path:` | String or `nil` | "Try again" target. |

## Markup

```erb
<div class="sr-banner sr-banner--warning">
  <svg class="sr-icon" aria-hidden="true">...</svg>
  <div class="sr-banner__body">
    <span class="sr-banner__title">Comics is read-only</span>
    <span>SnugRead won't rename or move files there. <a class="sr-link" href="...">Enable writing</a></span>
  </div>
</div>

<div class="sr-empty" role="alert">
  <svg class="sr-empty__art" aria-hidden="true">...</svg>
  <h1 class="sr-empty__title">We couldn't load your library</h1>
  <p class="sr-empty__text">The server didn't answer. Your books are safe on disk. Try again in a moment.</p>
  <a class="sr-btn" href="<%= request.fullpath %>">Try again</a>
  <p>Error 503, request <%= request.request_id %></p>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Info | `info-soft` background, info icon in `info` | `.sr-banner` |
| Success | `success-soft`, check icon | `.sr-banner--success` |
| Warning | `warning-soft`, triangle icon | `.sr-banner--warning` |
| Danger | `danger-soft`, alert icon, `role="alert"` | `.sr-banner--danger` |
| Hover | Only on the link or buttons inside | `.sr-link:hover` |
| Focus | Ring on the link, close or retry button | `:focus-visible` |
| Active | Retry button scales to 0.97 | `.sr-btn:active` |
| Disabled | n/a | n/a |
| Loading | Retry in progress: button keeps its label with a spinner | `aria-busy="true"` on the button |
| Full page | Lamp line drawing, display title, retry, request id in mono | `.sr-empty` + `role="alert"` |

In dark, every `-soft` token is the same night green, so the icon and the title carry the tone; that is deliberate and stays readable in grayscale.

## Stimulus and Turbo

- Flash messages render as banners in the layout. Dismiss is a `button` with `data-action="click->dismiss#remove"`, or `@stimulus-components/notification` when it should also auto-hide.
- Job results (rescan, import) arrive as `turbo_stream.replace "library_banner"`.
- Full-page errors come from `config.exceptions_app = routes` and an `ErrorsController` rendering `Sr::ErrorStateComponent`. Turbo Frames that fail use the `turbo:frame-missing` event to render the danger banner in the frame instead of breaking the page.
- Retry is a plain link to the same URL with `data-turbo-action="replace"`.

## Accessibility

- Danger banners and the full-page error use `role="alert"`; info and success use `role="status"`. Never both on one element.
- Every tone has its own icon plus a title in words.
- Copy says what happened and what to do next. The request id is selectable text, not an image.

## Don't

- Don't stack more than two banners on a page; merge them or link to a details page.
- Don't use the danger tone for warnings that need no action.
- Don't show stack traces or file system paths of other users in the full-page error.
