# 0004: Highlights are anchored by their text

- Status: accepted
- Date: 2026-12-23
- Extends: 0001, sections 4.4 and 6. Measured or read on 2026-12-23 unless noted.

A highlight made in the web reader must be displayed by native readers built on Readium, and the other way round. The web
reader places its highlights with an EPUB CFI, which the Readium navigators cannot resolve.

## Decision

The anchor is the quoted text and its context: `text.before`, `text.highlight` and `text.after` of the Readium Locator, the
same thing as the [W3C text quote selector](https://www.w3.org/TR/annotation-model/#text-quote-selector) (`prefix`, `exact`,
`suffix`). `href` names the section, `locations.progression` separates passages that are identical, context included.
`locations.cfi` stays as a shortcut of the web reader: it is used only when the text found there is the quoted one.

## Options compared

| | Text and context | EPUB CFI | DOM range (CSS selector and offsets) | Character offsets in the section |
|---|---|---|---|---|
| Web reader (foliate-js) | yes, own search | yes | possible | possible |
| Readium navigators | yes, natively: decorations and `go` use `locator.text` | no | `domRange` exists in the locator extensions, decorations ignore it | no |
| File corrected or replaced | found while the words are the same | lost or, worse, elsewhere | same | same |
| MOBI and AZW3 (native readers get a converted EPUB, 0003) | yes | no, another DOM | no | no |
| Copied text differs from the file | needs a tolerant search | not concerned | not concerned | not concerned |

Computing a CFI on the server from a quote, or a DOM range from a CFI, was rejected too: the server would open the book for
each highlight, and the clients would still need the text when the file changes.

## Search in the web reader

What readers copy is not the text of the file: line breaks and indentation become one space, a new paragraph is a space that
the file may not have, soft hyphens may be missing, `text-transform` changes the case, MathML letters become italic ones.
Both sides are therefore compared without spaces, soft hyphens, zero-width spaces and word joiners, and with case and
compatibility forms (NFKD) folded. The words themselves must be identical, and end where a character ends: "resume" is not found in
"resumé".

1. The CFI, when there is one and its text is the quoted one.
2. The section of `href`: every occurrence of the quote. The one with the most matching characters around it wins, then the one
   nearest to `progression`.
3. The other sections (unknown `href`: another edition, a converted Kindle book). The 30 characters on each side must match
   too, or as many as the context or the section has, and 30 in all, or the whole context when it is shorter: a title page that
   holds only the quoted words proves nothing.
4. Otherwise the highlight stays in the list with its text, marked as not found. It is never deleted, and never drawn on
   other words.

### Libraries

| | Maintenance | Verdict |
|---|---|---|
| `approx-string-match` (MIT), used by Hypothesis and by Readium | 2.0.3, 2026-11 | Finds the closest text, up to a number of errors. Spaces count as errors, and it always prefers an exact occurrence, even when the highlighted one only differs by a line break. Below, that is the "Readium" column |
| `dom-anchor-text-quote` (MIT) | last commit 2023-07 | Not maintained |
| `@apache-annotator/dom` (Apache-2.0) | archived in 2024 | Not maintained |
| `@recogito/text-annotator` (BSD-3-Clause) | 4.4.0, 2026-12 | A whole annotation layer with its own rendering, which foliate-js already provides |
| `search.js` of foliate-js (MIT, already bundled) | pinned (0001) | Ignores soft hyphens and joins spaces, but needs a space between paragraphs, has no context, and compares each position with a collator: too slow for long quotes |

None covers the need, so `app/javascript/reader/text_quote.js` does it with the DOM and `String.prototype.normalize`, without
a dependency.

## Proof

Random selections of whole words in 12 real EPUBs, one of them a second time with soft hyphens added: English, French, German,
Greek, Arabic, Hindi, Chinese, and Japanese with ruby, from Project Gutenberg, Standard Ebooks and the IDPF samples. Each
selection was copied by the script of the Readium Kotlin toolkit 3.4.0, then searched for in the same page, in Chromium.

| Selection | Number | Native highlight in the web reader | Same, with the exact search used before | Native highlight in Readium | Web highlight in Readium |
|---|---|---|---|---|---|
| A few words | 1,273 | 1,273 | 707 | 1,263 | 1,273 |
| A sentence | 1,275 | 1,275 | 370 | 1,262 | 1,275 |
| Several paragraphs (900 characters) | 1,275 | 1,275 | 44 | 1,266 | 1,275 |
| Long (4,000 characters) | 1,225 | 1,225 | 0 | 1,186 | 1,225 |

- 861 of these copies, two more books included, were saved as highlights and opened in the web reader itself: all were placed on
  the copied words, in the right section.
- Highlights made in the web reader in seven of these books were drawn by Readium's own decoration script.
- Not a full success: a linear algebra textbook whose text is mostly MathML. Native highlights were found in 205 of 248 cases; the
  others are one or two symbols repeated in a matrix, where 200 characters of context are only indentation. Web
  highlights were found by Readium in 213 of 248.
- These figures were measured before two rules were added: where a character ends, and 30 characters of context in all outside
  the section of `href`. The selections were whole words, which the first one does not refuse.
- In a fixed-layout book, only the visible text was checked. Vertical Japanese was placed correctly but not compared by eye.

## What clients send and read

To create a highlight (`POST /api/v1/highlights`):

```json
{
  "uuid": "1b4e28ba-2fa1-41d2-883f-0016d3cca427",
  "book_id": 42,
  "text": "the sea began to",
  "color": "yellow",
  "locator": {
    "href": "OEBPS/chapter03.xhtml",
    "type": "application/xhtml+xml",
    "title": "Chapter 3. The Storm",
    "locations": { "progression": 0.42, "totalProgression": 0.2871 },
    "text": { "before": "The wind rose and ", "highlight": "the sea began to", "after": " roar against the rocks." }
  }
}
```

- `href` and `locations.progression` are required. `totalProgression` orders the list and `title` is shown in it: send them.
- `text` of the locator is the anchor: always send it, with about 200 characters on each side. The best value is the text of the
  document, as DOM `Range.toString()` gives it, not trimmed or cleaned: Readium then finds it exactly. The text that Readium copies
  (`currentSelection()`) works in the web reader; Readium itself sometimes places it on another occurrence (table above).
- `text` next to `locator` is what lists display: at most 5,000 characters, cut by the server. The locator is at most 32 KB.
- `created_at` is optional: when the highlight was made, if it is sent later (0006).
- Do not send `cfi`.

To display a highlight, whoever made it: give its locator to the decorations of the section whose `href` it has. When
`text.highlight` is missing, use `text`. Never try it on another section without comparing the context: Readium accepts up to half
of the characters being wrong, and would draw it on other words.

When it cannot be located, and for an `href` that the file does not have (a web highlight in a MOBI or AZW3 book has
`section/<index>`), search all sections for the text with its context; if nothing matches, keep the highlight in the list with
its text and do not draw it.

## Existing highlights

They already have their text and 30 characters of context, so they work unchanged. New ones carry 200 characters, the whole text
(up to 5,000 characters instead of 1,000) and `progression`. A migration completes the quotes that were cut at 1,000 characters
and touches `updated_at`, so that clients fetch them again. A highlight made without network by a reader page older than this
decision can arrive later (0006): the server completes its quote the same way.

## Limits

- One changed word inside the quote is enough to lose the place. Accepting errors would also draw highlights on other words.
- A selection of more than 5,000 characters is drawn whole by the web reader, through its CFI, and up to 5,000 characters elsewhere.
- Spaces are ignored, so "a nice" also matches "an ice". The context separates them.
- PDF and comics still have no highlights (0001).

## Shared notes

A note shared with other readers (0010) carries the same anchor, and opens at its words. What decides who gets it does not
change: the quote must be in the text they read. The words after it can be on the page they have on screen, never further
than 200 characters past what they read. Its link names the note (`?shared_note=`), not its place, so the server decides again
each time it is opened.
