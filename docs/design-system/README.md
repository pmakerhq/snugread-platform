# SnugRead

SnugRead is a self-hosted e-book library with a web reader: upload books or point it at a folder, and it builds a tidy library and lets you read anywhere, with progress synced across devices. This design system is **Hearth by night**: a lamp-lit reading room in daylight, a night-green reading van after dark.

It is the single source for every SnugRead screen. Rails ViewComponents, Turbo and Stimulus code takes its colors, type, spacing, components and states from here, and nowhere else.

## Principles

1. **The books carry the color.** Chrome stays in warm greys (light) or night greens (dark). Covers, the shelf and one accent are the only saturated things on a screen.
2. **Calm first, playful in the details.** Stitched spines that open on hover, covers standing on a wooden shelf, a gentle page turn. Never confetti, never bounce.
3. **Readable before pretty.** Body text is 16px minimum, line height 1.5 for UI and 1.6 for reading, weights 400 and 600 only. Contrast is AA in light, dark and sepia.
4. **Nothing by color alone.** Every status pairs an icon with a word. Duplicates, errors, finished and reading states read the same in grayscale.
5. **Native first.** `<dialog>`, `<button role="switch">`, `popover`, `<input type="checkbox">`, `:focus-visible`. Stimulus adds behavior, never state classes: state lives in `disabled`, `aria-*` and `[open]`.

## Themes

Three themes, set with `data-theme` on `<html>` (app) or on the reader container (reading theme, independent of the app theme):

| Theme | Ground | Text | Accent | When |
| --- | --- | --- | --- | --- |
| `light` | `paper` #F5F2ED, `surface` #FDFCFA | `ink` #241C17 | tomato #C2331A | Default. |
| `dark` | `paper` #0E1C18, `surface` #142621 | `ink` #EEF3EA | ember #FF7A5C | Night green. Text on the ember accent is dark (`on-accent` #10201C). |
| `sepia` | `paper` #EFE2C6, `surface` #F6EBD3 | `ink` #3B2A1A | rust #A8341A | Reader theme; the app also accepts it. |

No `data-theme` follows `prefers-color-scheme`. The user preference (System, Light, Dark) is stored per user and rendered server side on `<html>` to avoid a flash.

## Color roles

Use roles, never hex values, in code.

- **Surfaces:** `paper` (page), `surface` (panels, cards, inputs), `sunk` (sidebar, wells, quiet buttons), `raised` (active nav item, hovered row).
- **Text:** `ink` (primary), `ink-muted` (metadata, placeholders, 4.5:1 or more), `ink-subtle` (disabled only).
- **Lines:** `line` (hairlines), `line-strong` (control borders, 3:1 or more).
- **Accent:** `accent` fill, `accent-hover`, `on-accent` text on it, `accent-soft` highlighted surface, `accent-ink` accent-colored text on `accent-soft`, `focus` ring.
- **Status:** `success`, `warning`, `danger`, `info`, each with a `-soft` background. Status text sits on its `-soft` color or on `surface`.
- **Decor:** `shelf` (plank under cover rows), `cover-1` to `cover-6` and `cover-ink` (generated covers), `scrim` (modal backdrop).

The accent is spent sparingly: one primary button per view, progress fills, the current nav icon, links. Two filled accent buttons side by side is a mistake: the second becomes `secondary` or `quiet`.

## Typography

| Role | Family | Use |
| --- | --- | --- |
| Display | Young Serif 400 | Page titles, section titles, card titles, generated covers. Never below 20px, never bold. |
| Interface | Atkinson Hyperlegible Next 400 and 600 | Everything else in the app. |
| Reading | Newsreader 400 and 500 | EPUB body in the reader (default 20/32). |
| Dyslexia-friendly | OpenDyslexic | Reader option; replaces Reading and Interface inside the reader. |
| Mono | Atkinson Hyperlegible Mono | File paths, checksums, API tokens. |

Scale (Tailwind `text-*` utilities carry size, line height and weight): `display-xl` 56/60, `display-lg` 44/50 (h1), `display-md` 32/38, `display-sm` 26/32 (h2), `display-xs` 20/26 (h3), `body-lg` 18/28, `body` 16/24, `body-strong` 16/24 600, `label` 14/20 600, `body-sm` 14/20, `caption` 13/18 (minimum), `button` 16 600, `reading-sm` 18/30, `reading-md` 20/32, `reading-lg` 22/36, `mono-sm` 14/20.

Rules: sentence case everywhere, no uppercase tracked labels, no italic for emphasis in the UI (the reader keeps the book's italics), `tabular-nums` for counts, percentages and sizes. Running text is capped at 70ch. Fonts are self-hosted as woff2 in the Docker image: a self-hosted app never calls Google Fonts.

## Spacing, radii, depth

- **Spacing:** 4px grid (`space-1` 4 to `space-24` 96; Tailwind `p-4` = 16px). Inside a group smaller than between groups: 8 inside a control, 16 between fields, 32 between sections, 48 between page bands.
- **Radii:** `radius-xs` 4 (spine side of covers), `radius-sm` 8 (checkbox corners, tooltips), `radius-md` 12 (inputs, nav items, rows, menus), `radius-lg` 16 (small cards, toasts), `radius-xl` 24 (panels, modals), `radius-2xl` 28 (app shell), `radius-full` (buttons, pills, toggles, progress). Covers are `4px 12px 12px 4px`: square at the spine, round at the fore-edge.
- **Depth:** `elevation-sm`, `elevation-md`, `elevation-lg` are soft, warm and offset downward in light; in dark they add a hairline ring because shadows disappear on green. `elevation-cover` belongs to book covers only. No glows, no hard offset shadows, no glass.

## Motion

| Token | Value | Use |
| --- | --- | --- |
| `duration-fast` | 120ms | Hover, press (scale .97), toggle knob |
| `duration-base` | 200ms | Menus, tooltips, tabs, toasts |
| `duration-slow` | 320ms | Modals, cover lift, series fan |
| `duration-page` | 480ms | Reader page turn |
| `ease-out-soft` | cubic-bezier(.2,.8,.2,1) | Default |
| `ease-in-out-page` | cubic-bezier(.4,0,.2,1) | Page turn, slides |

Under `prefers-reduced-motion: reduce` every duration token is 0ms, covers stop opening, skeletons stop breathing, and page turns become instant swaps. Motion never carries meaning on its own: a state change is always visible in its resting look.

## Iconography

Lucide icons, inline SVG, 2px stroke, round caps, `currentColor`. 20px in controls and nav, 16px inside pills and dense rows. Icons take the color of their text role. Icon-only buttons get an `aria-label` and a tooltip. No emoji, ever, in the interface.

## Imagery

The only pictures are book covers and author photos from the library. A book without a cover gets a generated one: `cover-N` chosen from a hash of the book id, title in Young Serif in `cover-ink`, the stitched spine on the left. Empty states use small line drawings in `ink-muted` (a book stack, an open book, a lamp), never stock illustrations or mascots.

## Voice and copy

English and French ship together (`config/locales/en.yml`, `fr.yml`, checked with `i18n-tasks`). Write like a friendly librarian: short, specific, warm, never cute at the reader's expense.

- Buttons name the action: "Upload books", "Merge duplicates", "Resume at 42%". Never "Submit" or "OK".
- Errors say what happened and what to do: "This file isn't a valid EPUB. Re-export it or remove it from the folder."
- No exclamation marks, no trailing periods on labels and buttons, no hype words.
- French uses typographic spaces before `:` `?` `!` and « guillemets ».

## Accessibility contract

- WCAG 2.2 AA in all three themes: text 4.5:1, large text, icons, control borders and focus rings 3:1.
- Every interactive target is at least 44 by 44px.
- `:focus-visible` ring: 3px `focus` outline, 3px offset. Never removed, never color-only change.
- Full keyboard use: menus and suggestions follow the ARIA APG patterns (arrow keys, Home, End, Escape, type-ahead); drag-and-drop lists also reorder with Move up and Move down buttons or Alt+Arrow keys; the reader turns pages with arrows, Space, Page Up and Page Down.
- Live updates (import progress, toasts, sync) are announced through an `aria-live="polite"` region; errors use `role="alert"`.
- Never color alone: icon plus word for every state.

## Using it in the Rails app

`app/assets/stylesheets/application.tailwind.css` imports two files from `app/assets/stylesheets/snugread/`:

- `tokens.css`: the role variables per theme, plus a Tailwind v4 `@theme inline` block so utilities read them (`bg-surface`, `text-ink-muted`, `border-line-strong`, `rounded-xl`, `shadow-cover`, `font-display`, `text-display-lg`, `dark:` and `theme-sepia:` variants). Durations and z-index have no Tailwind namespace: `duration-(--duration-base)`, `z-(--z-modal)`.
- `components.css`: the `.sr-*` component classes in `@layer components`, the same file this system's previews load.

Each component below names its ViewComponent, its markup and its states. Layout around components uses Tailwind utilities; component internals use the `.sr-*` classes. A new component, or a new variant of an existing one, is added here first and then built.
