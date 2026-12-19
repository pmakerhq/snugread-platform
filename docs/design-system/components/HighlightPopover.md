# HighlightPopover and AnnotationItem

Reader highlights (issue #47). Two parts: the popover that appears over selected text or an existing highlight, and the list entry shown in the reader's highlights drawer and on the book page.

## When to use

- Popover: after a text selection in a reflowable book (EPUB, MOBI, AZW3), or a click on a highlight, to pick a color, write a note or delete.
- Item (`.sr-annot`): one stored highlight in a list, in reading order.

When not to use: PDF and comics have no highlights in V1.

## Markup

```html
<div class="sr-hl-popover" popover="manual" role="dialog" aria-label="Highlight">
  <div class="sr-hl-popover__bar">
    <div class="sr-hl-popover__colors" role="group" aria-label="Highlight color">
      <button type="button" class="sr-hl-swatch sr-hl--yellow" aria-pressed="true"><svg class="sr-icon sr-icon--sm">...</svg><span class="sr-sr-only">Yellow highlight</span></button>
    </div>
    <button class="sr-btn sr-btn--ghost">Add note</button>
  </div>
  <form class="sr-hl-popover__note" hidden>...</form>
</div>

<li class="sr-annot sr-hl--green">
  <a class="sr-annot__link" href="...">
    <span class="sr-annot__meta"><span class="sr-annot__dot"></span>Green highlight · Chapter 3</span>
    <blockquote class="sr-annot__quote">Excerpt</blockquote>
  </a>
</li>
```

## Tokens

- New: `--hl-yellow`, `--hl-green`, `--hl-blue`, `--hl-pink`, one value per hue shared by every theme. They are chosen as mid-tones that stay visible on paper, night green and sepia. The text layer is never recolored.
- Popover: `surface`, `line`, `radius-md`, `elevation-lg`. Item: `line`, `hover`, `ink-muted`.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Swatch selected | Check icon and `ink` ring inside the 44px target | `aria-pressed="true"` |
| Note form | Textarea with Save and Cancel under the bar | `hidden` removed |
| Save error | Message in `danger` in a `role="status"` line | text set by the controller |
| Item hover | `hover` background | `:hover` |
| Not found | Warning pill "Location not found in this version of the book" | `hidden` removed |

## Accessibility

- Color is never the only signal: each swatch has a text label for screen readers and a check when selected; the highlight on the page has a solid underline besides the fill; list entries name the color in words.
- Swatches are 44px buttons. `h` highlights the current selection and moves focus into the popover. `Esc` closes the note form, then the popover.
- Highlights are drawn in an SVG overlay, never injected into the book's DOM.

## Don't

- Don't add more than four colors.
- Don't use the highlight hues for status or brand colors.
