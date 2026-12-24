# 0010 - Reading together

Status: accepted (2026-12). Issue #166, `docs/v2.md` section 11.

## Context

Readers of one instance want to leave each other notes in a book, and to agree on how far to read before talking about
it. Both can spoil a story, and both can tell where someone is. The app and the API are used by the same people, so what
the page hides but the server sends is told.

## Decisions

**The server decides, each time it is asked.** A note, a name or a "there" that a reader may not have is never sent:
not hidden in the page, not in a count, not in a live message, not in an error. There is one way to each:
`SharedNotes` for notes, `SharedGoal.visible_to` for stopping points.

**Private by default.** Nothing that existed is shared by the migration. A note is shared one by one, by its author,
who can stop at any time. A highlight without a note cannot be shared.

**A name, never the email address.** `User#name` is empty until the user chooses one, and it is asked for the first time
something is shared. It is not unique: a refusal would tell that someone has it.

### Shared notes

- `Books::ReadText#passed?` says what was read past. It is the rule of the story so far
  ([0008](0008-story-so-far.md)): an uncertain position gives fewer notes. A note of a chapter still on screen may
  wait for the next one. It follows the position: whoever starts the book again meets the notes again on the way.
- `annotations.share_token` marks a shared note and is the only id others get. Row ids would tell how many highlights
  were made in between. Sharing again gives another one.
- Of the locator, others get the place and the words around it, not what a client may have added, nor any date.
- The answer never says that notes wait further on. The text read is computed whether or not there are any, so the time
  it takes does not tell either.
- `GET /api/v1/books/{id}/shared_notes` is the whole list each time. A list of changes would need tombstones, which would
  tell about notes the reader was never given.
- The own highlights of a user, their search, export and sync hold their own data only, as before. An admin has no more
  rights here than a member.

### Stopping points

- A `SharedGoal` is an open invitation: every active reader sees who suggests it, the book and how far. There is no list
  of readers to choose from, which would show who has an account.
- Members see each other's name and whether each **got there**. It is a boolean without a date. It is set when a position
  is saved or the book is marked as read, stays when they go back, and is forgotten when they leave.
- **A stopping point never moves.** If it could, its owner would find where someone is by moving it step by step. The next
  one is a new goal, which everyone joins again. One goal per reader and book.
- The title of the last chapter can tell the story: it is given to who chose it, and to others once they got there.
- Declining tells nobody. Leaving takes the name away. Ending is for who started it, and also happens when they leave.
- Someone removed sees neither this goal nor the one that replaces it, and gets the answer of a goal that does not
  exist. Once a goal was ended without a next one, everyone is invited to a new one again.

### When things change

| What happens | Notes | Stopping points |
| --- | --- | --- |
| Author or owner disabled | Hidden, back if enabled again | Hidden, back if enabled again; members leave the list |
| Account deleted | Deleted | Deleted with what they started, and their membership |
| Book in the trash, failed or gone | Nothing is given | Nothing is given |
| Book started again | Notes further on wait again | Those who got there stay there |
| Two devices | The server uses the position read last | Any device can get there |

Every member of an instance sees every library today. If that changes, `Book.browsable` in `SharedNotes`, `SharedGoal`
and `SharedNoteJob` is where the libraries of the user come in.

### Live updates

Solid Cable carries an empty signal: "ask again". What each may see is decided when their page asks.
`ReadingTogetherChannel` only gives a user their own stream, even with a name copied from another page. For a note, the
signal goes to readers who have read past it, from a job, so that nobody behind gets a hint and the author learns
nothing from the time it takes. In the reader only the panel is refreshed, never the page of the book.

### Without network

- **Sharing needs the network.** A note written offline is private, is sent like any other when the network is back, and is
  shared by hand after that. Sharing by itself, hours later, would publish something its author may have changed
  their mind about.
- **A device never shares by surprise.** An edit says whether its author was looking at a shared note (`previous_shared`).
  If they were not, because another device shared it meanwhile, the note takes the new text and is private again. An edit
  of a shared note stays shared.
- **Positions sent late count.** Someone who read up to the stopping point without network, on any device, is there once
  that device is back, even if they were on an earlier page since. What was read before joining is not looked for in them.
- **Notes of others are never kept on a device.** They come in a frame of their own, sent with `no-store`, outside the
  pages a kept book stores. Otherwise a withdrawn note, or one of someone who was removed, would stay readable.
  Nothing in the pages of [0006](0006-offline-reading.md), nor in what `kept_books.json` answers, depends on what others
  do. The panel says that it needs a connection.

## Consequences

- Whoever sees a note may remember it or have copied it: withdrawing does not undo that.
- "There" tells that someone read at least that far. This is what joining agrees to, and the page says so before.
- Comics and PDF have stopping points but no notes, since they have no highlights.
- Row ids of goals follow each other. Someone removed could guess that another goal was started, not on which book.
