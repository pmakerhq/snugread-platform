# DictionarySheet

What the dictionaries of the server say about the selected word (`Reader::DictionarySheetComponent`, `reader-lookup` controller), on a BottomSheet. Opened by the "Look up" action of the selection popover.

## When to use

A word or a short expression, up to four words. The action leaves the popover for a longer passage. Without a dictionary for the language of the book, and with Wiktionary off, neither the action nor the sheet is rendered: nothing says that a feature is missing.

## Markup

The field holds the word, ready to be corrected. The answer is a Turbo Frame of `Books::DefinitionsController`:

```html
<section class="grid gap-3">
  <h3 class="sr-h3 break-words" lang="en" dir="auto">tide</h3>
  <div class="sr-definition" dir="auto">...</div>
  <p class="m-0 text-body-sm text-ink-muted">Harbour English Dictionary</p>
</section>
```

The HTML of a dictionary is reduced on the server to text formatting: no link, image, style or color of its own.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Loading | Spinner and "Looking up" | the frame is emptied first |
| Entries | Headword, definition, name of the dictionary; Wiktionary has a link and its licence | server |
| No entry | "No entry for ..." and advice on the form to try | server |
| Wiktionary did not answer | Said as such, not as "no entry" | server |
| No network | Banner with `signal-slash`, "You're offline", "Try again". Asked again every 4 seconds while the sheet is open, as in [ReadingRecall](ReadingRecall.md) | `hidden` removed |
| Refused (signed out, too many requests) | Danger banner, the word stays in the field | `hidden` removed |

## Accessibility

- The answer is in an `aria-live="polite"` region.
- The field and the headword carry the language of the book. The language of a definition is not known: a dictionary may translate.
