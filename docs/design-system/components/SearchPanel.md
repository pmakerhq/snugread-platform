# SearchPanel and ReturnPill

"Search in this book": a Drawer with the field and the results by chapter, and the pill that brings the reader back to their page after a jump. Used by the EPUB, MOBI, AZW3 and PDF readers.

## When to use

- **Search panel** (`Reader::SearchPanelComponent`): looking for words in the open book. The library has its own [SearchField](SearchField.md).
- **Return pill** (`Reader::ReturnComponent`): any feature that shows another page without moving the reading position. It is already in the page: a feature only dispatches `reader:peek`.

When not to use: contents, bookmarks and highlights are deliberate moves. They go through `goTo` and `goToLocator`, save the position, and have no pill.

## Markup

```erb
<%= render Reader::SearchPanelComponent.new(book: @book, finished: @finished) %>
<%= render Reader::ReturnComponent.new %>
```

A result is a button whose whole surface is the target:

```html
<section class="sr-results">
  <h3 class="sr-results__chapter"><span dir="auto">Chapter 4</span> <span class="sr-results__count">12</span></h3>
  <ol class="sr-drawer__list">
    <li><button type="button" class="sr-result" aria-current="true"><span dir="auto">the words <mark>around</mark> it</span></button></li>
  </ol>
</section>
```

## No spoilers

The search stops at the furthest page the reader reached. "Include pages I haven't read" is off each time the book opens. The panel never says that something was left out: "No match in the pages you have read" is shown whether or not there is one further on. A book that was read to the end has no checkbox.

## Show a page without moving the position

```js
this.dispatch("peek", { prefix: "reader", detail: { target } })
```

`target` is anything foliate-js can go to (`{ index, anchor }`, a CFI), or `{ page, show }` in a PDF. Give `locator` instead for a place saved as one. Until the reader turns a page, every `reader:relocate` has `held: true`: the position is not saved, and nothing that follows the reader should take the page as read. The next page turn ends it, and the position is saved from there, as after a jump from the contents.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Searching | Count and percentage of the book, Stop button; results are already there and can be opened | `hidden` removed |
| Stopped | What was found stays | |
| No match | Sentence, and "Search the whole book" when the search was limited | `hidden` removed |
| Result opened | Panel closes, the match is marked in `accent` on the page, the pill appears | `aria-current="true"` on the result |
| More than 10 results in a chapter | "Show N more" adds 100 | `hidden` |
| Pill | "Back to 42%" or "Back to page 12", Results, close. Leaves after going back, or after 5 page turns | `hidden` |

## Accessibility

- `/` and Ctrl or Cmd+F open the panel, focus and select the field. With the panel open, Ctrl or Cmd+F is the browser's own. Escape closes the panel even when the field has text.
- The number of matches is announced once, when the search ends, not at each result.
- The match is underlined and bold in the list: not color alone.

## Don't

- Don't tell how many matches are ahead of the reader.
- Don't use the pill for a move that is saved.
