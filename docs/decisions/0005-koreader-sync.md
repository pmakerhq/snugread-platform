# 0005: KOReader sync

- Status: accepted
- Date: 2026-12-23

KOReader ships a progress sync plugin (`kosync`) that can talk to any server. SnugRead answers its protocol at its own
address, `https://<instance>/koreader`, so the plugin works unmodified. Everything below was read in the source, then checked
against KOReader v2026.07.1 (Linux build, virtual display) syncing with a development instance.

Sources: `koreader/koreader` at `59679ca2` (`plugins/kosync.koplugin/main.lua`, `KOSyncClient.lua`, `api.json`,
`frontend/util.lua`) and `koreader/koreader-sync-server` at `46ef6b84`.

## The protocol

Every request has `accept: application/vnd.koreader.v1+json`. All but registration have `x-auth-user` (the username) and
`x-auth-key` (the MD5 of the password, in lowercase hexadecimal). Bodies are JSON. The plugin adds the path to the address
typed by the user, with or without a trailing slash.

| Request | Success | Refusal the plugin understands |
|---|---|---|
| `GET /users/auth` | 200 `{"authorized":"OK"}` | 401: shows `message` |
| `POST /users/create` `{username, password}` | 201 | 402: shows `message` |
| `PUT /syncs/progress` `{document, progress, percentage, device, device_id, metadata?}` | 200 `{document, timestamp}` | 401: dropped |
| `GET /syncs/progress/:document` | 200 `{document, progress, percentage, device, device_id, timestamp}`, or `{}` when unknown | 401 |

Errors are `{"code": 2001, "message": "..."}`:

| Code | Status | When |
|---|---|---|
| 2001 | 401 | wrong username or password, disabled user |
| 2003 | 403 | malformed body, percentage that is not a number, no progress |
| 2004 | 403 | no document |
| 2005 | 402 | registration, always: accounts and passwords are made in SnugRead |
| 2007 | 403 | document outside `[A-Za-z0-9_]{1,64}` |
| 2000 | 429 | rate limited |

What the plugin does with the answers shapes ours:

- Any other status (403, 429, 5xx) is shown as "Unknown server error" at sign-in, and puts a push in a queue. The queue is
  sent in order and stops at the first failure, so a push refused for good would hold back every later one. A percentage out of
  range is therefore clamped, and the oldest documents are dropped when a user has too many: neither is refused.
- 202 is an expected status but not a success: the push is queued again.
- An answer from the same `device` and `device_id` is ignored, and so is one with the same percentage (4 digits) or progress.
- An answer without `percentage` reads "No progress found for this document". One with a percentage but no `progress` crashes.
- An XPointer that does not exist in the book opens **page 1**. SnugRead only sends pointers it is sure of (below).

`document` is the partial MD5 of the file (1 KB at offsets 0, 1 KB, 4 KB, 16 KB... up to 1 GB), or the MD5 of its file name
when the user chose that method. The first offset is `lshift(1024, -2)`, which LuaJIT evaluates to 0 and not to 256.

`progress` is a page number for PDF and comics, and an XPointer of CREngine for the rest, such as
`/body/DocFragment[7]/body/div/p[22]/text().89`: the 7th document of the spine, elements counted per name, then a character
offset where runs of white space count for one.

## Decisions

**Password.** The key is an unsalted MD5 sent with every request, so whoever reads it once can use it: it is the secret, not
a hash. The user gets one generated password for KOReader (16 lowercase letters without i, l and o, 72 bits, easy to type on
an e-ink keyboard), never the account password, valid for this protocol only. It is shown once and can be replaced or
revoked. The table holds the SHA-256 of the key, compared in constant time. A slow hash adds nothing to 72 random bits.
The username is the email address of the account. HTTPS stays the only protection of the key on the way, as for any password.

**Rate limits.** 20 refused sign-ins a minute per IP address, 300 requests a minute per user (a device back online sends its
queue at once). A device with the right password is not slowed down by someone guessing from the same address.

**Matching.** `book_digests` holds both digests for every book, recorded when the file is imported, renamed or rewritten, and
filled in the background for existing books. Earlier digests are kept, those of the backups included: the copy on a device does
not change when SnugRead writes metadata into its own. Two different books with the same file name match neither. Among copies
of the same file, the one the user reads wins.

**Positions.** A push for a book of the library is saved as ordinary progress (web reader, API, statistics) with the device
name `KOReader (<model>)`, and as received in `koreader_positions`. A pull returns the received position as long as it is the
newest, so KOReader devices stay exact between themselves, and otherwise converts the newer place, with the device `SnugRead`
or the name of the browser. Conversion:

| Format | KOReader to SnugRead | SnugRead to KOReader |
|---|---|---|
| EPUB | CFI, and the measures of the web reader | XPointer, to the character when the rank of the text is certain, to the nearest element before it otherwise, to the start of the chapter when its markup is broken |
| PDF, CBZ, CBR | page, and the percentage as KOReader counts it | page, or the percentage when a client saved no page |
| MOBI, AZW3 | percentage | nothing: "No progress found" |

100% on the device is 100% here, so a finished book is marked as read.

**Unknown documents** are stored and served back, so two devices sync a book SnugRead does not have. At most 1000 per user.

**Statistics.** Pushes go through the same recorder as every client: a jump of more than 20% of the book adds no page.

**EPUB files without Zip64 fields.** `rubyzip` 3 adds Zip64 extra fields to every entry it writes, and CREngine refuses such an
EPUB as "unsupported or invalid". SnugRead no longer writes them. An EPUB rewritten by an earlier version keeps them until its
next metadata change.

## Limits

- The plugin sends no time with a queued push. One made offline a week ago looks like the newest place when it arrives, as with
  the reference server.
- It tells no language: refusals at sign-in are in the default language of the instance, English.
- It was run on KOReader for Linux, not on an e-reader.
