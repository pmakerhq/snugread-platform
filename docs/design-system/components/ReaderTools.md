# ReaderTools

The Tools button of the reader toolbar with its sheet, and the actions of the selection popover. These are the two places where a reader feature plugs in: neither needs a change to `reader_annotations_controller.js` or to another feature.

## When to use

- **A tool** works on the open book: search, listen, notes, bookmarks, sleep timer. It gets a row in Tools.
- **A selection action** works on the selected passage: note, look up, share, copy. It gets a button in the popover.

When not to use:

- How the page looks goes in the display settings (`Reader::SettingsComponent`), or in the page layout panel of comics (`Reader::ComicLayoutComponent`).
- A tool the open book cannot offer is left out of its reader's view. It is never shown disabled.

## The toolbar

Back, title, contents, bookmark, display settings, Tools. Comics have no contents and put their page layout there instead. With these a 390px screen is full: do not add a button to it. From 1024px, a tool registered with `toolbar: true` also gets its own button before Tools. Only Search and Listen use it.

## Add a tool

1. **Render its panel**, a `<dialog>` with an `id`, next to the other panels at the end of the reader's view (not in the toolbar, which comics hide). Use the Drawer for a list, the BottomSheet for anything else. The library's `dialog` controller closes it:

   ```erb
   <div data-controller="dialog">
     <dialog id="search_panel" class="sr-drawer" aria-labelledby="search-title" data-dialog-target="dialog" data-action="click->dialog#backdropClose">
       <div class="sr-drawer__head">
         <h2 class="sr-h3" id="search-title"><%= t("...") %></h2>
         <%= render Sr::IconButtonComponent.new(icon: "x-mark", label: t("..."), data: { action: "dialog#close" }) %>
       </div>
       <div class="sr-drawer__body">...</div>
     </dialog>
   </div>
   ```

2. **Add its row** to `Reader::ToolsComponent`, in each view that supports it: `readers/show.html.erb` (EPUB, MOBI, AZW3), `readers/pdf.html.erb`, `reader/comic_component.html.erb`. Order: Search in this book, Listen, Story so far, Characters, Reading together, Notes and highlights, Bookmarks, Sleep timer.

   ```erb
   <% tools.with_tool(icon: "magnifying-glass", label: t("..."), panel: "search_panel", toolbar: true) %>
   ```

3. **Register its Stimulus controller**, if it has one, in the entry point of each reader: `reader.js`, `pdf_reader.js`, `comic_reader.js`.

A tool without a panel gives an action instead. The sheet closes first, then the action runs. A block shows the state of the tool at the end of its row:

```erb
<% tools.with_tool(icon: "moon", label: t("..."), data: { action: "reader-sleep#toggle" }) do %>
  <span data-reader-sleep-target="left"></span>
<% end %>
```

| Param of `with_tool` | Values | Default |
| --- | --- | --- |
| `icon:` | Heroicon name (required) | |
| `label:` | What the tool is, two to four words (required) | |
| `panel:` | `id` of the dialog the row opens | `nil` |
| `data:` | Data attributes; `action:` is required without a `panel:` | `{}` |
| `toolbar:` | `true` adds a toolbar button from 1024px | `false` |
| `hidden:` | `true` for a tool only the browser can offer: its controller shows it, or removes it | `false` |

## Open a panel from code

From a shortcut, or from a selection action, dispatch `reader:open-panel` on any element of the reader. In a Stimulus controller:

```js
this.dispatch("open-panel", { prefix: "reader", detail: { panel: "search_panel" } })
```

Always go through this event or `reader-tools#open`, never through `showModal()`: they close the open panel and the selection popover first. The panel then receives `reader-tools:opened`, whose detail is the one of the event, so an action can say more than which panel to open (`{ panel: "characters_panel", name: "Mr. Darcy" }`). When the last panel closes, the focus goes to the page. A shortcut must not run while a panel is open: check `document.querySelector("dialog[open]")`.

## Add a selection action

1. **Write a component** that renders `Reader::SelectionActionComponent` and names its own controller. `Reader::CopyTextComponent` is the example to copy.

   ```erb
   <%= render Reader::SelectionActionComponent.new(icon: "book-open", label: t("..."),
         data: { controller: "reader-lookup", action: "reader:selection@window->reader-lookup#select reader-lookup#open" }) %>
   ```

2. **Render it** in the block of `Reader::AnnotationPopoverComponent` in `readers/show.html.erb`. Order: Note (built in), Look up, Character, Share quote, Copy text.

3. **Listen to `reader:selection`**, dispatched each time the popover opens, on a new selection or on a highlight that was clicked. `@window` is required: the event is dispatched above the popover.

   | `event.detail` | |
   | --- | --- |
   | `text` | The passage as a reader would type it: a blank line between paragraphs, no line wrapping left from the file. Show it, copy it, search for it. |
   | `range` | The DOM `Range` in the book's document. Its `toString()` is the raw text of the file. |
   | `doc` | The document of the section |
   | `index` | The position of the section in the book, from 0 |

   An action about the note of a highlight listens to `reader-annotations:current@window` instead: `event.detail.annotation` is the highlight that is open (`id`, `note`, `shared`), or null, each time it is created, changed or deleted. `Reader::NoteShareComponent` uses it, on a line of its own under the actions.

   The event comes before the popover is placed, so an action may set `this.element.hidden` to leave when it does not apply (a dictionary for a whole paragraph).

An action that needs more room than its button opens a panel, which closes the popover: "Share quote" and "Look up" are a `Reader::SelectionActionComponent` with `reader-tools#open`, and their panel hears `reader:selection` on its own. A panel that has something to prepare listens to `reader-tools:opened`, dispatched on its dialog each time it opens. PDF and comics have no selection popover.

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Sheet open | BottomSheet: from the bottom on a phone, under the toolbar from 640px | `[open]` |
| Row or action hover | `hover` background | `:hover` |
| Focus | 3px `focus` ring | `:focus-visible` |
| Action not available | Not displayed, the others take the space | `hidden` |
| Action done | The label says so ("Copied") until the next selection | text set by its controller |

## Accessibility

- Rows are 44px buttons in a list, actions are 56px high. The label is always visible: the icon is never alone.
- One panel at a time. Escape closes it and the focus goes to the page, so the arrow keys turn it at once.
- An action that changes its label repeats the result in a `role="status"` element of its own.
- Selection labels are one or two short words, in French too: five fit side by side at 390px, more wrap to a second row.

## Don't

- Don't add a sixth button to the phone toolbar, or a "coming soon" row.
- Don't put a count on a row that tells about pages the reader has not reached.
- Don't add a primary button to either place.
