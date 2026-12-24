# ReadingRecall

Two Drawers of the reader that answer "where was I?" and "who is this?" from the pages already read: **Story so far** and **Characters**. Opened from Tools, from the offer shown to someone back after two weeks, and from a selected name.

## When to use

- Text quoted from the open book outside its page: use `.sr-excerpt`, so it reads as the book does.
- A list the reader may not need, inside a panel: use `.sr-fold`.

When not to use:

- A user's own highlights: HighlightPopover and the notes panel (`.sr-annot`).
- Anything from pages the reader has not reached. There is no "show anyway".

## Structure

One column, in this order. A part with nothing to show is left out, never shown empty.

| Panel | Parts |
| --- | --- |
| Story so far | Where you stopped (chapter, last paragraphs) · What happened (assistant only) · Chapters read · Your last highlights · Previously in this series, one fold per finished volume |
| Characters | Find a name · In the latest pages · In this book · Only in earlier volumes |
| One character | Back link · name · other names it shares · who this is (assistant only) · passages, twenty at a time |

The book's own words come first; what the assistant writes comes after and says so. With the assistant off, the panels are complete and do not mention it.

## Markup

`readers/_recall_panels.html.erb` renders both Drawers with the `reader-recall` controller. Their content is a Turbo Frame (`recaps/show`, `characters/index`, `character/show`) loaded each time the panel opens.

```html
<div class="sr-excerpt" lang="en"><p>It is a truth universally acknowledged…</p></div>
<p class="sr-excerpt">Then <mark>Mr. Darcy</mark> came in.</p>
<p class="sr-annot__meta">Chapter 3</p>

<details class="sr-fold" id="volume_12"><summary>A Tale of Two Cities</summary>…</details>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Loading | Spinner and "Looking back at what you have read" | `loading` template |
| No network | Banner with `signal-slash`, "You're offline", "Try again". Asked again every 4 seconds while the panel is open: it opens by itself, on the name that was chosen | `offline` template |
| Not loaded | Danger Banner, "Try again" | `error` template |
| Nothing read, no names, name not found | One bold line and one muted line, no illustration | server |
| Can be asked | One secondary Button: "Sum up what I have read", "Ask the assistant who this is" | server |
| At work | Spinner, "Summing up part 3 of 12. You can keep reading." Chapters fill in as they come | frame reloaded every 4 seconds while the panel is open |
| Model busy | "It tries again in 5 minutes" | server |
| Failed, unreachable | Warning Banner, "Try again". The rest of the panel stays | server |
| Written | Text in `font-sans`, then "Written by the assistant from the pages you have read. It can be wrong." | server |

The offer is a Toast with an action. It comes once per absence, moves no focus, blocks nothing and leaves after 15 seconds.

## Accessibility

- The name found is a `<mark>`: `accent-ink` on `accent-soft` and a heavier weight, not color alone.
- Going to a name puts the focus on it; going back puts it at the top of the list, and the scroll where it was. After a request, the focus is on the waiting line.
- One `role="status"` region per panel says that the assistant is at work, has answered or failed.
- Text of a book has the `lang` of the book.
- Rows, folds and buttons are at least 44px high.

## Don't

- Don't link a passage to its page: turning there would move the saved position.
- Don't count mentions in the list. The number says little, and a big one next to a small part tells something.
- Don't show the text of the assistant in the font of the book.
