# 0006: Offline reading in the browser

- Status: accepted
- Date: 2026-12-24

"Keep on this device" makes a book open with no network, and what is read, highlighted or bookmarked meanwhile reaches the
server later, with its original time. Two rules come before every feature: a book that says it is kept opens, and nothing
the reader did is lost.

## How a kept book opens

The browser keeps **the reader page of each kept book**, exactly as the server rendered it, next to its file.

| | One page per book (chosen) | One offline shell fed from IndexedDB |
| --- | --- | --- |
| Reader code | The three readers, unchanged | A second way to start each reader, kept in step for ever |
| After an upgrade | Page and assets are kept together, so an old page still finds its scripts | The shell can meet records written by an older version |
| Language, theme, reader settings | In the page; fetched again when they change | Copied to IndexedDB and applied again by our own code |
| Another user on the same browser | The cache is named after the user and removed with it | Same |
| Cost | About 60 KB a book | None |

A `stamp` tells when a page is out of date: app version, language, reader settings, comic layout, book metadata, bookmarks
and highlights (`KeptBooks`). `GET /kept_books.json` returns it with the version of the file, the last position and the next
volume. The browser compares on each page load and fetches again only what changed.

Online, a kept book still opens the page of the server. After 4 seconds without an answer, or with a 502, 503 or 504, the
kept page opens. Its file always comes from the device: the bytes of a version never change. The rest of the app is not
kept: without network every other address opens **On this device**.

The page is fetched with `?keep=1`: nobody is reading it, so the server must not spend on it what it shows only once, like the
offer of a recap after two weeks away. Panels that the server makes for the position of the moment (story so far, characters)
are not kept. They say that they need the network and open by themselves when it returns. The dictionaries stay on the server
and do the same. Searching in the book, notes in place and quotes only need the file, so they work without network; the image
of a quote takes the kept cover.

## Where things are

| Store | Name | Holds |
| --- | --- | --- |
| Cache Storage | `snugread-v2` | Assets, the "On this device" page, `offline.html` |
| Cache Storage | `snugread-book-<user>-<book>-<version>` | One version of one book: file, reader page, cover, comic pages, highlights |
| IndexedDB `snugread` | `copies` | The kept books and their downloads |
| | `positions` | One per book: the current position, and the trail not confirmed by the server yet |
| | `changes` | Highlights and bookmarks to send, in order |
| | `meta` | Current user, clock difference with the server, options |

`idb` wraps IndexedDB (8.0.4, ISC, October 2026). A key-value wrapper gives one store, where
several are read by user and the changes form an ordered queue; a query library adds a layer nothing here needs. The Workbox modules were read and not used: background sync replays requests without checking who is
signed in, and range requests need the whole file in memory.

## Downloads

- The service worker downloads, so changing page or closing the tab does not stop it at once. Pages wake it every 15 seconds,
  because browsers stop a worker that nobody talks to.
- A file comes in pieces of 4 MB (`Range`), a comic page by page. An interrupted download goes on from the missing pieces.
- A book is only marked as kept when every piece is there and the server still has the same version. A changed file is
  downloaded next to the old copy, which opens until the new one is complete.
- The worker answers `Range` requests of the PDF reader from the pieces, so a file of several hundred MB is never whole in
  memory.
- Browsers without a background download API stop when the last tab closes, and go on at the next visit.

## Sending

- Everything is written to IndexedDB first, then sent: at once, on page load, when the network is back, every few seconds to a
  minute after a failure, and with Background Sync where it exists.
- The server accepts `read_at` (positions) and `created_at` (highlights, bookmarks), kept between the arrival of the book in
  the library and now: nothing is dated in the future. The browser corrects its clock with the one of the server.
- **The latest position by time wins.** The other one comes back in the answer (`other`) and a toast offers it: "Go to page
  212". It stays on offer until it is taken or dismissed.
- `read_at` is when someone read, `updated_at` when the server heard of it. "Last read" is always the first one
  (`ReadingProgress#read_at`, `ReadingProgress::READ_AT` in SQL); clients that sync go by the second.
- A position travels with its `trail`, one entry a minute, so reading sessions and statistics land on the right day.
- Sending twice changes nothing: positions are recognized by their time, highlights and bookmarks by the UUID given by the browser.
- An expired session keeps the queue and asks to sign in.
- What the server refuses for good (a book that was deleted) stays listed on the page until the reader discards it.

## Who sees what

- Requests carry `X-SnugRead-User`. The server answers 401 when someone else is signed in: a CSRF token outlives a change of
  user, so it is not enough.
- Signing out removes everything kept for the user. It warns first when something is not sent, and refuses without network,
  because the session would stay open on the server.
- When another user signs in after an expired session, the books of the first one are removed. Their unsent reading stays,
  invisible, and leaves when they sign in again.

## Limits

- Browsers only allow this over HTTPS (and on localhost).
- Safari has no Background Sync, may clear a site after weeks without a visit, and separates the storage of a home screen app
  from the one of the browser. "Ask the browser to keep them" calls `navigator.storage.persist`. An evicted book is noticed at
  the next visit and says so.
- Reader settings, comic layout, renaming a bookmark, the story so far, the characters, the dictionaries and everything
  outside the readers need the network.
- When the server takes more than 4 seconds to send a page, the kept one opens. If that answer held the offer of a recap, the
  offer is not seen; the panel stays in Tools.
- "Not on mobile data" depends on `navigator.connection`, which Safari and Firefox do not have.
- Someone with access to the unlocked device can read what is kept, like any file on it. An account that is disabled on the
  server keeps its copies until the browser signs out or another user signs in.
