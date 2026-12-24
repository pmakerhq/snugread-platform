# ReadingTogether

What readers of an instance share: notes in the margin, and a stopping point they agree on. One panel in the reader, one block on the page of a book, one on the home page. The rules are in [decision 0010](../../decisions/0010-reading-together.md).

## When to use

- `Together::GoalComponent`: a stopping point, joined or suggested.
- `Together::NoteComponent`: a note someone else wrote. The user's own go in `Annotations::ItemComponent`.
- `annotation_shares/_share`: under a note of the user, to share it or stop.

When not to use:

- On an instance with one reader: nothing of this is displayed (`ReadingTogether.available?`).
- To tell how far someone else is. No screen does.

## Structure

| Place | Content |
| --- | --- |
| Panel "Reading together" (Drawer, from Tools) | Stopping points, "Choose a stopping point", then notes from other readers |
| Page of the book | The same frame, under the description |
| Home page | Stopping points joined, and those not answered yet. Absent when there is none |
| Selection popover, notes list | Share with other readers · Shared, Stop sharing |

In a note, who wrote it and what they say come first, the passage after in `font-reading` muted, then the chapter and "Open in the book". In the reader the passage is shown without moving the position, with the way back of [SearchPanel](SearchPanel.md).

## The line at the foot of the page

`.sr-together-cue` takes the place of the chapter title in the footer when a note was passed and not read yet: "Camille left a note". It has the height of the text it replaces, so the page is not laid out again, and a 44px target. It opens the panel, and goes once the panel was opened. No badge, no color of its own, nothing on the text of the book.

```html
<button type="button" class="sr-together-cue"><svg …/><span class="truncate">Camille left a note</span></button>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| No stopping point | One sentence and the secondary Button | server |
| Suggested by someone | Who, how far, what joining shows; Join and No thanks | server |
| Joined, on the way | "Up to 42% of the book", "You are at 31%."; pill "On the way" with `book-open` | server |
| There | Success pill "There" with `check-circle`. "Everyone is there." when all are | server |
| Got there while reading | A Toast, once | `reader-together` |
| No name yet | A "Your name" field in the same form, once | server |
| No note to show | "The notes other readers share appear here once you have read past them." The same whether some wait or not | server |
| No connection | One sentence and "Try again" | `error` target |

## Accessibility

- A state is an icon and a word, never color alone.
- The line at the foot is a button with a visible label, repeated once in a `role="status"` region.
- After a request the focus goes to what replaced the button that was pressed.
- The remove button names the person: "Remove Ana".

## Don't

- Don't say how many notes wait, or that some do.
- Don't show a date, a percentage or a progress bar for anyone else.
- Don't give the title of the last chapter to someone who has not got there.
- Don't put marks on the text for the notes of others: they show pages already left, and the text belongs to the author.
