# Toast

A small card in the bottom right corner with a status icon, a title, one line of detail, an optional link and a dismiss button, for results of something the user just did or that just finished.

## When to use

- Results of an action or background job: "Imported 12 books", "Progress synced", "Couldn't read germinal.epub".
- Rails flash messages after a redirect.

When not to use:

- Errors on a form field: inline with TextField.
- A lasting condition (library offline, update available): a banner on the page.
- Anything the user must decide on: Modal.

## ViewComponent

`Sr::ToastComponent`

| Param | Values | Default |
| --- | --- | --- |
| `tone:` | `:success`, `:info`, `:warning`, `:danger` | `:info` |
| `title:` | One short sentence, no period (required) | |
| `body:` | Detail line | `nil` |
| `dismissible:` | Close button | `true` |
| `timeout:` | Milliseconds before auto-dismiss; `nil` keeps it. `:danger` never auto-dismisses | `6000` |

Slots: `with_action`: one link or secondary button under the text, in `.sr-toast__action` ("Go to page 212", "Sign in"). A toast that asks something has `timeout: nil`.

`Sr::ToastRegionComponent` renders the `.sr-toasts` container once in the layout, with `id="toasts"`, and turns `flash` into toasts.

## Markup

```erb
<%= turbo_stream.append "toasts", Sr::ToastComponent.new(tone: :success, title: "Imported 12 books",
      body: "Added to Classics. 2 duplicates were skipped.") %>
```

```html
<div class="sr-toasts" id="toasts" aria-live="polite">
  <div class="sr-toast sr-toast--success" role="status" data-controller="notification">
    <span class="sr-toast__icon"><svg class="sr-icon" viewBox="0 0 24 24" aria-hidden="true">...</svg></span>
    <div class="sr-toast__body">
      <span class="sr-toast__title">Imported 12 books</span>
      <span>Added to Classics. 2 duplicates were skipped.</span>
    </div>
    <button type="button" class="sr-icon-btn" aria-label="Dismiss" data-action="notification#hide">...</button>
  </div>
</div>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | `surface` card, `line` border, `elevation-md`, `radius-lg`, rises in `duration-base` | `.sr-toast` |
| Hover | Auto-dismiss timer pauses | controller |
| Focus | Timer pauses while focus is inside; the dismiss button shows its ring | `:focus-within` |
| Active | Not applicable | |
| Disabled | Not applicable | |
| Loading | Not a toast: show progress in the page (Progress) and send the toast at the end | |
| Error | `danger` icon, `role="alert"`, stays until dismissed | `.sr-toast--danger` |
| Success / info | Icon in `success` or `info`; text stays `ink` | `.sr-toast--success`, `--info` |
| Dismissed | Removed from the DOM | controller |

## Stimulus and Turbo

- `notification` controller from stimulus-components: auto-hide after a delay, `hide` action for the close button. Pause on `mouseenter` and `focusin`.
- From the server: `turbo_stream.append "toasts", ...` in controller responses, or `broadcast_append_to` from a Solid Queue job (import finished) over Solid Cable.
- After a redirect, the layout renders flash into the same region.

## Accessibility

- The region has `aria-live="polite"`; success and info toasts use `role="status"`, danger uses `role="alert"`.
- Never move focus to a toast. Keep the action reachable by Tab; actions in toasts must also exist elsewhere (the import log page), since the toast may vanish.
- 6 seconds minimum before auto-dismiss, no auto-dismiss for errors.
- Icon plus words; the tone is never only the color.

## Don't

- Don't show more than 3 toasts at once; collapse repeats ("Imported 40 books").
- Don't use a toast for a form validation error.
- Don't put the only way to undo or retry inside a toast that disappears.
