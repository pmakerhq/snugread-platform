# Screen mockups

Every V1 screen has a mockup on the SnugRead screens canvas (Claude Design). Build the page from its
mockup, with the components in `docs/design-system/components/` and the tokens in
`app/assets/stylesheets/snugread/tokens.css`. Mockups use sample data: public-domain books, generic
user names.

Canvas: https://claude.ai/artifact/6UuHdQfXpgV8ASa97PcFr4 (board name in brackets).

## Browse

| Screen | Board | Theme | What it shows |
| --- | --- | --- | --- |
| Home | `ScreenHome` | light | Continue reading card with progress and last device, recently added shelf, on deck (next in series), quick stats line. |
| Home, mobile | `ScreenHomeMobile` | dark, 390 x 844 | Same content stacked, bottom bar (Home, Library, Search, Lists, You). |
| Tonight | `Tonight` (components/Tonight.md) | light, dark, sepia | On top of the home page: one book with its cover, the reason, Read and Something else; "How long do you have?" with up to three things that fit. Two columns from 1024px. With a single library, the library page is the home page. |
| Libraries | `LibraryCard` (components/LibraryCard.md) | light, dark | One LibraryCard per library: a shelf of five covers on a plank (dashed places and the initial when empty), name, books, series and authors, size and last added, kind and read-only pills, importing pill; admins also see "to review" and "problem files" links. 1 column at 390, 2 from 768. |
| Library | `ScreenLibrary` | light | Status tabs (All, Reading, To read, Read), smart-shelf chips, sort select, grid or list toggle, cover grid with status and format, bulk selection with a floating action bar, pagination. |
| Series | `ScreenSeries` | dark | Series stack header, "6 of 20 read", books in reading order with numbers, a missing volume shown as "Not in library", continue the series card. |
| Author | `ScreenAuthor` | light | Initial avatar, name, years, short bio, books grouped by series then standalone. |
| Book | `ScreenBook` | light | Large cover, title, author, series position, Resume, "Add to list" menu open, metadata grid (format, size, pages, language, ISBN, file path and SHA-256 in mono), description, progress per device, possible duplicate notice. |
| Home, returning highlights | `Passage` (components/Passage.md) | light, dark, sepia | "From your highlights" above the libraries (above the books when there is one library): one to three passages in columns, title and author, "Show again later" and "Not this one"; absent when there is nothing to show. |
| Search | `/search`, no board | light, dark, sepia | Exact results as ListRows with the words found. For a description of four words or more, or when nothing matches exactly, "Closest books" comes first, in a lazy frame with a skeleton of rows: each row says in bold what matched (what it is about, how it begins, a page you have read), then the excerpt, three lines at most. A short query gets a "See the closest books" link instead. States: nothing typed, nothing found, only close books. |
| Library map | `LibraryMap` (components/LibraryMap.md) | light, dark, sepia | Tabs Map and List. Map: shelves of up to four covers in four columns, neighbours next to each other; a narrow screen pans over it. List: the same areas as ListRows, with books and the closest areas named. An area has its book grid, then the areas close to it. Linked from the account menu; absent without a map. |
| Highlights | `Passage` (components/Passage.md) | light, dark, sepia | Search field, book select, count and Export (Markdown), then passages grouped by book, last highlighted book first, in reading order; states: no highlight yet, no result, book not available. Linked from the account menu. |

## Manage the library

| Screen | Board | Theme | What it shows |
| --- | --- | --- | --- |
| Upload | `ScreenUpload` | light | Target library select (writable libraries only), dropzone in dragover state, per-file rows: uploading, analyzing, done, duplicate (links to the existing book), error with a plain message. |
| Library settings | `ScreenLibrarySettings` | light | One expandable card per library; managed versus external folder as radio cards; external folder is read-only by default, with its path, last scan, Scan now, watch toggle, write toggle off, "never modifies or deletes" banner; danger zone (books stay on disk). |
| Duplicates | `ScreenDuplicates` | dark | Group list with review state, "4 of 12 groups reviewed", two candidates side by side with a radio to keep one, differing fields marked with an icon and a word, Merge, Not duplicates, Skip; Delete file only for a managed copy. |
| Trash | `ScreenProblems` pattern | light, dark | Admin page: count and total size, retention note, a table of deleted books (cover, title, original path in mono, deleted at and by whom, size) with Restore and "Delete permanently" (Modal confirm, safe button focused). The book page offers Delete (Modal confirm) in writable libraries and a read-only note otherwise; a duplicate member offers "Keep only this one" (Modal listing the copies that move to the trash and those a read-only library keeps). |
| Problem files | `ScreenProblems` | light | Tabs by reason with counts, rows with reason pill, library, path, detected at, Retry, Ignore, Copy folder path; one row expanded with technical details in mono. |
| Collections and reading lists | `ScreenCollections` | light | Collection cards with cover mosaics; an open reading list with drag items, one being dragged, Move up and Move down buttons, share toggle. |
| Review queue | `ScreenDuplicates` pattern | light, dark | One card per AI suggestion: cover thumbnail, a Field / Current / Suggested table with a "Changes" pill on rows that differ, a File row from the current path to the path it would move to (or "Stays where it is" for read-only libraries), confidence and "Confirmed by ..." or "Not confirmed" pills, Accept, Edit, Reject and a Select checkbox. Keyboard: j/k move between cards, a accepts, r rejects. "Accept selected" opens a modal listing each rename before it runs. |
| Background activity | `ScreenProblems` pattern | light, dark | Admins only. "Needs your attention" link tiles (`.sr-stat`): suggestions to review, duplicates, problem files, failed jobs. Then four sections of job rows (ListRow): Now (running, spinning "Running" pill, started ago), Waiting (one `<details>` per kind with a count pill, then scheduled jobs with their reason: "Metadata services cooling down until 15:42", "Database busy, retrying at 15:42"), Problems (reason in words with icon, technical details in mono, Retry, Discard with confirm), Done recently (finished ago, duration). Reloads every 5 s while visible, paused while focus is inside; plain page without JS. |
| Change history | Book page section | light, dark | Collapsed `<details>` table: when, field, before, after, source; one "Restore the file from ..." button per backup taken before SnugRead wrote into the file. Admins only. |
| Saved filters | `ScreenSavedFilters` | light | Filter list, builder rows joined by "and", match all or any, live count, preview shelf, Save filter modal open. |

## Read, stats, onboarding

| Screen | Board | Theme | What it shows |
| --- | --- | --- | --- |
| EPUB reader | `ScreenReaderEpub` | sepia | Minimal top bar, book text in Newsreader 20/32 at 65ch, progress footer, display settings panel: theme swatches, font (including OpenDyslexic), size, line height, margins, justify, page turns or scroll. |
| PDF reader | `ScreenReaderPdf` | dark | Page number input, zoom, fit width, thumbnail rail, light page on the dark ground. |
| Comic reader | `ScreenReaderComic` | dark | Full-bleed spread, page scrubber mirrored for right to left. "Page layout" panel without a scrim: one page, two pages or scroll, direction, fit, shift by one page. See components/ComicReader.md. |
| EPUB reader, mobile | `ScreenReaderMobile` | dark, 390 x 844 | Display settings as a bottom sheet. |
| Reader tools | `ReaderTools` (components/ReaderTools.md) | light, dark, sepia | Toolbar with contents, bookmark, display settings and Tools. Tools is a bottom sheet (a panel under the toolbar from 640px) with one row per tool the book supports: Search in this book (also in the toolbar from 1024px), Listen, Story so far, Characters, Notes and highlights, Bookmarks, Sleep timer. The selection popover has the colors, then a row of actions with the icon over the label: Add note, Look up, Character, Share quote, Copy text. |
| Search in the book | `SearchPanel` (components/SearchPanel.md) | light, dark, sepia | Drawer with the field, "Include pages I haven't read", the count and Stop while it searches, then the results under their chapter with the words around the match. A result closes the drawer and marks the match on the page; a pill over the footer has "Back to 42%", Results and close. |
| Note in place | `NotePopover` (components/NotePopover.md) | light, dark, sepia | Popover at the reference: "Note 12" and close, the note in the book's own formatting, "Go to note". |
| Share quote | `QuoteSheet` (components/QuoteSheet.md) | light, dark, sepia | Bottom sheet with the image as it will be shared, then the primary button (Share image, or Download image) and the text version. |
| Look up | `DictionarySheet` (components/DictionarySheet.md) | light, dark, sepia | Bottom sheet with the word in a field, then the entries of each dictionary with its name. |
| Listen and sleep timer | `Listen` (components/Listen.md) | light, dark, sepia | Listening: the left of the footer becomes previous sentence, play or pause, next sentence, voice and speed, stop; the sentence has a light accent wash and a dashed line. Otherwise the footer has the chapter, "12 min left in chapter", the timer and the percent. Time up: the page is dimmed, a card at the bottom says "Good place to stop" with Keep reading and Bookmark this page. |
| Audiobook player | `Audiobook` (components/Audiobook.md) | light, dark, sepia | The left of the footer becomes 15 seconds back, play or pause, 30 seconds forward, chapters and speed, close; the time left in the chapter counts the audio. The sentence is marked as with the voice when its time is known, else "Estimated place" with a pin beside the percent. The sheet has the speed and the chapters. |
| Attach an audiobook | `/books/:id/audiobook/new`, no board | light, dark, sepia | Admins only. "Looks like this book" first, then the other audiobooks of the libraries with a search; title, author, length, library and path, one Attach button each. The book page then has a Listen button and the Audiobook panel. |
| On this device | `/kept_books`, no board | light, dark, sepia | What this browser keeps. The last book read on top with its cover and "Continue at 42%", the others as ListRows with size, percent read and author, downloads first with their progress, reasons in words under the title. Beside it (below on a phone): space left as a storage gauge, the "Keep the next volume of a series" toggle, "Ask the browser to keep them". Banners: offline, changes waiting, changes refused. Without network it is the whole app, with only the logo above it. See components/KeepOffline.md. |
| Story so far, Characters | `ReadingRecall` (components/ReadingRecall.md) | light, dark, sepia | Two Drawers opened from Tools. Story so far: the last paragraphs before the page in Newsreader, what happened and a recap of each chapter when the reading assistant is on, chapters read, last three highlights, a fold per finished volume of the series. Characters: a "Find a name" field, names in the latest pages then the others; a name opens its passages with the name marked. A toast offers the first one after two weeks away. The selection popover gets "Character" when the selection looks like a name. |
| Reading together | `ReadingTogether` (components/ReadingTogether.md) | light, dark, sepia | A Drawer opened from Tools, the same block on the page of the book, and a section of the home page. A stopping point: how far, then each reader with a pill, There or On the way, never a position; or an invitation with Join and No thanks. "Choose a stopping point" is one select of chapters (a page number for PDF and comics). Then the notes others shared that were read past: name, note, passage in Newsreader. In the reader a line takes the place of the chapter at the foot of the page: "Camille left a note". States: nothing yet, no name yet, no connection. |
| Reading stats | `ScreenStats` | light | One main chart (minutes per day, current week in accent), three figures, most-read authors with thin bars, finished shelf. |
| KOReader sync | Account page | light, dark | Opened from a card of the account page. State pill ("No device yet", "Connected" with the last sync and its device), then three numbered steps (`.sr-step__mark` with the number), each naming the KOReader menus in bold. What has to be typed on the e-reader sits in a surface card at the step that needs it: label, 20px mono value, Copy. The password is created in step 2, shown once in groups of four letters, takes the focus, and is replaced by its creation date afterwards. A warning banner when the address only works on this computer. Help for an unmatched book and "Turn off" close the page. |
| Year in reading | `ScreenStats` pattern | light, dark, sepia | `/stats/years/:year`, linked from the statistics. Tabs for the years with reading. The poster (YearPoster) beside one sentence ("41 h 20 min with 17 books, 14 finished"), the longest evening and the authors with their time; under them the covers of the finished books, the other books read, and the books only marked as read, apart. What has no data is absent: no zero, no empty month, no comparison. |
| Sign in | `ScreenSignIn` | light | Magic link form, "Check your inbox" with resend countdown, invalid email state. |
| First-run setup | `ScreenSetup` | light | Steps named Your account, First library, Ready; managed or external folder radio cards, folder path with validation, what happens next. |

## Patterns built inline in the mockups

These patterns appear in the mockups but are not yet `.sr-*` components. Add each one to the design system
(artifact, then `components.css` and a card here) before building the first screen that needs it:

- ~~Radio card~~ done: see components/RadioCard.md (library type, setup, language).
- ~~Segmented control~~ done: see components/SegmentedControl.md (read status, reader settings as the radio variant; grid or list toggle later).
- ~~Data table~~ done: see components/DataTable.md (problem files, duplicate comparison): header row, aligned columns, row states.
- ~~Step indicator~~ done: see components/StepIndicator.md (setup, onboarding), `aria-current="step"`.
- ~~Bottom sheet~~ done: see components/BottomSheet.md (reader settings), a panel under the toolbar from 640px.
- Filter chip (library smart shelves), 44px tall, `aria-pressed`.
- Breadcrumb, stat figure card, settings card with danger zone, collection mosaic, metadata `dl` grid.
- Spinner (`.sr-spin` exists; the analyzing upload row uses it).
