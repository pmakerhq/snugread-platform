# Tonight

The top of the home page: one book for tonight with the reason it is suggested, and "How long do you have?" with what fits in that time.

## When to use

- Once, above the libraries, or above the books when there is a single library (that page is then the home page). `/tonight` shows it alone, for its Turbo Frames and without JavaScript.
- Never as a carousel, never with a second suggestion next to the first, never in a panel of its own: it sits on `paper`, the cover carries the color.

## ViewComponent

`TonightComponent`

| Param | Values | Default |
| --- | --- | --- |
| `tonight:` | `Tonight.new(user)` (required) | |
| `minutes:` | The chosen time, one of `Tonight::Fits::CHOICES` | `nil`: no answers |
| `heading:` | `:h2` on the home page, `:h1` alone on its page | `:h2` |
| `focus:` | Keeps the keyboard focus on the button after "Something else" | `false` |

It renders nothing when there is no book to suggest and none was refused today.

## Anatomy

1. **Heading** "Tonight" (`sr-h2`).
2. **The book**: cover (96px wide on phones, 136px from 640px), title (`sr-h3`, links to the book page), first author in `ink-muted`, the reason in `body`, then **Read** (the only primary button of the page) and **Something else** (secondary). On phones the buttons go under the cover, so they stay on one line.
3. **How long do you have?**: the radio variant of SegmentedControl (15, 25, 45 min, 1 hr or more), saved nowhere, submitted on change.
4. **What fits**: at most three ListRows as links to the reader: thumb, title, what to read of it, and at the end "about 25 min" with "at your pace" or "average pace" under it.

One column below 1024px, two from there: the book on the left, the time on the right.

## Copy

- The reason is a fact from the reader's own data, with a date only when the date is known: "Next in Sherlock Holmes. You finished The Memoirs of Sherlock Holmes 2 days ago."
- No judgement of the book ("a great read"), no reproach ("it has been waiting for 8 months"), no chapter title: those ahead would tell what happens.
- Every duration says "about", and whose pace it follows.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Default | One book, no answers | `Tonight#suggestion` |
| Time chosen | Up to three rows under the control | `minutes:` |
| Nothing fits | "Nothing here fits in 15 minutes." in `ink-muted` | no answers |
| All refused | "That's all for today. The books you set aside come back tomorrow." and **Bring them back** | `Tonight#refused?` |
| No book | Not rendered; `/tonight` shows an EmptyState | `Tonight#suggestion` |
| Loading | The frame keeps its content until the answer arrives | Turbo |

## Stimulus and Turbo

- Two frames: `tonight` (the book) and `tonight_fits` (the answers). "Something else" posts inside the first one.
- `tonight` controller: gives the time zone of the device to the refusal, reloads the answers after a refusal, and keeps the chosen time when a live update morphs the page.
- `auto-submit` on the time; its button is the fallback without JavaScript.

## Accessibility

- Both frames are `aria-live="polite"`; the focus stays on "Something else", so it can be pressed again.
- The time is a native radio group: arrow keys change it.
- The cover repeats the title link, so it is hidden from assistive technology and from the tab order.
- Targets are 44px or more; no motion of its own.
