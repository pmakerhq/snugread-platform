# StepIndicator

A horizontal list of named steps with one marked as the current step, for the setup wizard and the user welcome. Part of `Sr::WizardComponent`.

## When to use

- Multi-step flows with a fixed, short list of steps (3 to 5): first-run setup, user onboarding.

When not to use:

- Switching between views of the same page: use Tabs.
- Long forms: split the page instead of adding steps.

## ViewComponent

`Sr::WizardComponent` renders the indicator, the content, and the back, next and skip actions.

| Param | Values | Default |
| --- | --- | --- |
| `steps:` | Step keys, in order (required) | |
| `current:` | Key of the current step (required) | |
| `scope:` | i18n scope of the step names (`<scope>.step_names.<key>`) and the "Step 2 of 5" text (required) | |
| `form:` | DOM id of the step form; the next button submits it from the actions row (required) | |
| `next_label:` | Next button text | "Continue" |
| `back_path:` | Adds a Back link | `nil` |
| `skip_path:` | Adds a Skip button (POST) | `nil` |

## Markup

```html
<p class="sr-steps__count">Step 2 of 5</p>
<nav aria-label="Setup progress">
  <ol class="sr-steps">
    <li class="sr-step sr-step--done"><span class="sr-step__mark"><svg class="sr-icon sr-icon--sm" aria-hidden="true">...</svg></span>Welcome<span class="sr-sr-only">, done</span></li>
    <li class="sr-steps__rule sr-steps__rule--done" aria-hidden="true"></li>
    <li class="sr-step" aria-current="step"><span class="sr-step__mark"></span>Admin account</li>
    <li class="sr-steps__rule" aria-hidden="true"></li>
    <li class="sr-step"><span class="sr-step__mark"></span>Library</li>
  </ol>
</nav>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Done | `success-soft` disc with a check, label in `ink`, success rule behind it, "done" for screen readers | `.sr-step--done` |
| Current | `accent` disc with a dot, label 600 weight | `aria-current="step"` |
| Upcoming | Empty 2px ring in `line-strong`, label `ink-muted` | default |
| Mobile (under 640px) | Only the current label stays visible; "Step 2 of 5" above the list names the position; gaps tighten to 8px and a long current label wraps so the row never scrolls | media query |

## Accessibility

- `nav` with a label, an ordered list, `aria-current="step"` on the current item, and the visible text "Step 2 of 5".
- State is never color alone: check icon, dot and ring, plus a screen reader word for done steps.
- The steps are not links: a wizard resumes at the right step, it does not let people jump.

## Don't

- Don't use it for more than 5 steps.
- Don't make future steps clickable.
