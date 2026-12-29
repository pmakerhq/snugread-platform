<p align="center">
  <img src="design/brand/lockup.svg" alt="SnugRead" width="280">
</p>

<p align="center"><strong>A simple, self-hosted e-book library with a web reader. Your whole library, synced on every device, reading progress included.</strong></p>

[![CI](https://github.com/pmakerhq/snugread-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/pmakerhq/snugread-platform/actions/workflows/ci.yml)
[![Docker](https://github.com/pmakerhq/snugread-platform/actions/workflows/docker.yml/badge.svg)](https://github.com/pmakerhq/snugread-platform/pkgs/container/snugread-platform)
[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue.svg)](LICENSE)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/screenshots/library-dark.webp">
    <img src="site/screenshots/library-light.webp" width="880" alt="A SnugRead library sorted by recently added, with public-domain covers, reading times and read statuses">
  </picture>
</p>

## Features

- **Formats**: EPUB, MOBI, AZW3, PDF, CBZ and CBR, read in the browser. Comics read left to right or right to left,
  one page, two pages or as one long strip.
- **Web reader**: resumes where you stopped, progress synced across devices, bookmarks, highlights and
  annotations (reflowable formats), display settings (font, size, theme, margins). Installable as a PWA.
- **Offline reading**: **Keep on this device** stores a book in the browser. It opens without network, and positions,
  highlights and bookmarks made meanwhile are sent when the network is back, with their original time. The
  **On this device** page lists what is kept and the space left. Needs HTTPS.
- **Libraries**: several libraries, each bound to a folder and shown as a card with a shelf of its covers.
  Managed folders receive uploads; external folders (a NAS share, an existing collection) are mounted
  read-only by default. Books stay plain files on disk, usable by other tools.
- **Trash**: a deleted book waits in the trash (admins, **Trash**) for `SNUGREAD_TRASH_DAYS` days with its
  progress, bookmarks, annotations and lists, and can be restored; then its file is deleted for good.
- **Import**: folder watcher plus hourly rescan, background analysis with live status pills, a header
  indicator for all background work, a **Background activity** page for admins (what runs, waits, failed and just finished, in
  plain words, with Retry and Discard) and a badge on the account menu counting what needs a look, duplicate
  detection with **Keep only this one** (the other copies go to the trash), a page listing problem files,
  EPUB repair. Heavy analysis runs in worker processes of its own, at low CPU priority, so pages stay
  fast during a large import (measured on a 10,000-book library). Damaged PDFs whose index
  pdf-reader cannot follow still import through Poppler, with a warning and a **Try to repair** button
  (qpdf, original backed up first). A failed book is never moved, and converter or placeholder names
  ("PDF Converter", "Unknown"...) found in files are never kept as authors or titles.
- **Metadata**: title, authors, series, language, publisher, ISBN, description, subjects and cover
  extracted from the files, series inferred from paths, editing one book at a time or in bulk.
- **Libraries**: move selected books and their files from one library to another without losing reading data.
  Renaming a library renames its folder.
- **Identification**: books without an ISBN are identified on your server first, from an ISBN printed in
  the text, the back-cover barcode (`zbarimg`) or scanned pages (`tesseract` OCR). Online catalogues
  (Open Library, Google Books, the BnF) then fill the gaps, and a cover comparison can pick the right
  edition. A provider that is rate limited is skipped for a while; the others still complete the book.
  All online lookups can be turned off.
- **Optional AI identification** (off by default): when everything else leaves a book without a reliable
  title, author or series, a vision model reads its cover and first pages, through a local
  [Ollama](https://ollama.com) server or Claude Haiku. Its answer is checked against the catalogues; what
  they do not confirm waits in a review queue, unless it changes nothing. See [Privacy](#privacy).
- **Review and verified books**: a review queue (`/review`, admins) shows current and suggested values side
  by side with the file's new path, to accept, edit or reject one at a time (keyboard `j`, `k`, `a`, `r`) or
  in bulk after a preview of every rename. "Identify with AI" runs on a selection and only fills the queue.
  A book is marked **Verified** once its title and authors are confirmed, written into the file and the file
  sits at its place in the folder tree. Every metadata change is recorded in the book's history, and a file
  can be restored from the backup taken before it was rewritten.
- **Write-back**: in writable folders your edits, and optionally the values confirmed by a catalogue, are
  written into the files: the EPUB package, `ComicInfo.xml` in CBZ, the PDF Info dictionary. CBR is never
  rewritten. Values suggested by AI alone are never written.
- **Organization**: series, authors, collections, ordered reading lists, read status (to read, reading,
  read), filters (added dates, publication years, tag, format and more), saved filters and smart shelves.
- **Search**: full-text search across book content and metadata (SQLite FTS5).
- **Finding a book you half remember**: "the novel with a lighthouse and two sisters". Descriptions are searched word by
  word, or, with an embedding model on your own [Ollama](https://ollama.com) server, by meaning and across languages;
  each result says what matched. The same model draws a **library map**: shelves of books about the same things, next to
  the shelves they have something in common with, as a map or as a list.
- **Highlights**: one page gathers every passage you highlighted, with a search in quotes and notes and a Markdown
  export, for one book or all. Up to three of them a day come back on the home page, further and further apart as you
  keep them; one you dismiss stays away.
- **Listen**: the voices of your device read the book from the current page, sentence by sentence, and the page follows.
  Online voices are used only if you choose one. A sleep timer stops at the end of the chapter or after 15, 30 or 45
  minutes, and the footer shows the time left in the chapter at your own pace.
- **Audiobooks**: put an M4B file, or a folder of MP3 files, in a library and attach it to its book from the book page.
  Listening turns the pages, turning the pages moves the audio, and both share one position. The files are never
  changed. EPUB files with their own narration play as they are. See [Audiobooks](#audiobooks).
- **KOReader sync**: an e-reader running KOReader shares its reading position with SnugRead, both ways, through
  the progress sync plugin it ships with and a password made for it. Set it up in three steps from your account
  page. How it works: [decision 0005](docs/decisions/0005-koreader-sync.md).
- **Tonight**: the home page suggests one book and says why, and answers "How long do you have?" with what
  fits, at your own pace. Nothing leaves the server.
- **Story so far and characters**: back after two weeks, the reader offers to show where you stopped, your
  last highlights and the chapters behind you. Select a name to see every passage you have read that mentions
  it. Nothing comes from pages you have not reached. An optional reading assistant (off by default, see
  [Privacy](#privacy)) adds a recap of each chapter and says who someone is so far. How it works:
  [decision 0008](docs/decisions/0008-story-so-far.md).
- **While reading**: search in the book by chapter without going past the page you reached, footnotes in place,
  a passage shared as an image or text, and words looked up in the [dictionaries](#dictionaries) you add to the
  server.
- **Reading together**: share a note with the other readers of your instance, who see it once they have read past
  the passage, or agree on a place to stop and see who got there. Nobody sees where you are, and nothing is shared
  until you do it. How it works: [decision 0010](docs/decisions/0010-reading-together.md).
- **Statistics**: reading activity over time, with CSV export, and a private page per year with a poster to download.
- **Multi-user**: the first account is the admin, who invites or creates the others. Each user has their
  own progress, statuses, bookmarks, annotations and lists. Sign in with a password or a magic link.
  English and French.
- **REST API**: `/api/v1` with bearer tokens, incremental sync and generated OpenAPI documentation.
- **Safe by design**: originals are backed up before any change, daily database snapshots, optional
  continuous replication with Litestream.

## Screenshots

Every book shown is in the public domain. More on [snugread.com](https://snugread.com).

**One book for tonight, and the highlights that come back**

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/screenshots/home-dark.webp">
    <img src="site/screenshots/home-light.webp" width="880" alt="The home page suggests The Gods of Mars for tonight, asks how long you have, and shows three past highlights">
  </picture>
</p>

**The web reader, with the characters met so far**

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/screenshots/characters-dark.webp">
    <img src="site/screenshots/characters-light.webp" width="880" alt="Pride and Prejudice open in the reader, with a panel listing the passages already read that name Darcy">
  </picture>
</p>

**Comics**

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/screenshots/comic-dark.webp">
    <img src="site/screenshots/comic-light.webp" width="880" alt="A Little Nemo in Slumberland page by Winsor McCay in the comic reader">
  </picture>
</p>

## Android app

A native app for phones and tablets, connected to your own server: read with or without network, listen, and find the
same place and highlights as on the web. It is in development and not on a store yet.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/screenshots/android-hero-dark.webp">
    <img src="site/screenshots/android-hero-light.webp" width="880" alt="The Android app on a tablet, with a library of books, and on a phone, with The Secret Garden to resume and a book for tonight">
  </picture>
</p>

<p align="center">
  <img src="site/screenshots/android-reading.webp" width="880" alt="Three phones: a page of The Secret Garden in light, the display settings in sepia, and the same page at night">
</p>

## Quick start

You need Docker with Compose.

```sh
curl -O https://raw.githubusercontent.com/pmakerhq/snugread-platform/main/docker-compose.yml
docker compose up -d
```

Open http://localhost:3000. On a fresh instance a setup wizard creates the admin account and your first
library. Health check: `http://localhost:3000/up`.

Nothing else is required: the database is created and migrated on start, and a secret key is generated
and kept in the storage volume. Images are published to GitHub Container Registry for `linux/amd64` and
`linux/arm64`:

| Tag | Content |
| --- | --- |
| `latest` | Latest release |
| `X.Y.Z`, `X.Y` | A specific release |
| `edge` | Latest commit on `main` |

### Volumes

A single volume, mounted at `/rails/storage`, holds everything SnugRead owns: the SQLite databases,
managed libraries (`library/`), [dictionaries](#dictionaries) (`dictionaries/`), covers and thumbnails
(`images/`), caches (`cache/`) and backups (`backups/`). Images and caches are disposable and can be regenerated from the books. External book
folders are separate bind mounts, see [Libraries](#libraries).

### Upgrading

```sh
docker compose pull
docker compose up -d
```

Migrations run automatically on start. Pin a release tag instead of `latest` if you prefer controlled
upgrades, and take a [backup](#backups) first.

Some migrations also queue background work once, so existing libraries benefit from new import rules
without a manual step. Upgrading from 0.2.1 or earlier, for example:

- books stuck on "Looking up metadata" behind a rate-limited provider are released;
- PDFs that failed as malformed are analyzed again, and authors or titles that were really tool names are
  removed, then those books are analyzed and looked up again;
- books still named after their file and without ISBN are looked up once more (local identification
  first), unless `SNUGREAD_AUTO_ENRICH=false`;
- new tables and columns hold the admin settings, the review queue and the change history. AI
  identification stays off until an admin turns it on under **Settings**.

Upgrading from 0.3.0 or earlier:

- `MISSION_CONTROL_USER` and `MISSION_CONTROL_PASSWORD` are gone, and so is the `/jobs` dashboard:
  background jobs are followed, retried and discarded from the **Background activity** page. Remove both
  variables from your environment.
- `SNUGREAD_HOST` and `SNUGREAD_PROTOCOL` are deprecated: replace them with `SNUGREAD_URL`, e.g.
  `SNUGREAD_URL=https://books.example.com`. They still work for links in emails, with a warning in the
  logs, but only `SNUGREAD_URL` restricts the hosts answered and turns on HTTPS. See
  [Run on your own domain](#run-on-your-own-domain).
- Book analysis, metadata lookups and search indexing now run in worker processes of their own: plan for
  about 300 MB more memory for the container.
- Deleting a book now moves it to the trash, purged after `SNUGREAD_TRASH_DAYS` days (default `30`).

Upgrading from 0.3.1 or earlier:

- "Write corrected metadata into files" is now on by default for new installs; an existing choice is kept.
  When it is on, corrections found before it was turned on are written into the files once (EPUB, CBZ and
  PDF in writable libraries, original backed up first). Turning it on later does the same.

Upgrading from 0.3.5 or earlier:

- MOBI and AZW3 books, imported until now with a wrong title and without author or cover, are analyzed again
  in the background. Fields you edited are kept.

Upgrading from 0.5.2 or earlier:

- EPUB, PDF, MOBI and AZW3 books are read again once in the background, after all other work, to record where
  each of their sections starts. Search keeps working meanwhile, and the text itself is not stored twice.

In managed and writable libraries, books that end up better identified are then moved to their place in
the folder tree. Expect some background activity, and requests to the online catalogues, after the first
start.

### Run on your own domain

Out of the box SnugRead answers on any address over plain HTTP, which is what you want on
`localhost:3000`. To serve it on your own domain, set its public address:

```sh
SNUGREAD_URL=https://books.example.com
```

That address then rules everywhere: links in emails, the default email sender
(`noreply@books.example.com`), the API documentation and live updates. Requests for any other host are
refused (except `localhost` and `127.0.0.1`, and the `/up` healthcheck); add more names with
`SNUGREAD_EXTRA_HOSTS`. With an `https://` address, SnugRead trusts the proxy in front of it to terminate
TLS: it sends `Strict-Transport-Security` and marks cookies secure.

SnugRead is an installable PWA. Browsers only register the service worker and offer "Install" over HTTPS
(or on `localhost`), so put the container behind a TLS reverse proxy.

**With the bundled Caddy.** `docker-compose.yml` ships an optional [Caddy](https://caddyserver.com)
service that gets and renews the certificate automatically, using the [`Caddyfile`](Caddyfile) next to it.
Point the domain's DNS at your server, open ports 80 and 443, then:

```sh
echo "SNUGREAD_URL=https://books.example.com" >> .env
docker compose --profile caddy up -d
```

**With your own proxy** (nginx, Traefik, a tunnel...), forward to the container's port and keep the
original `Host` header; also send `X-Forwarded-Proto` and `X-Forwarded-For`. For nginx:

```nginx
location / {
  proxy_pass http://127.0.0.1:3000;
  proxy_set_header Host $host;
  proxy_set_header X-Forwarded-Proto $scheme;
  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
  client_max_body_size 500m;
}
```

Traefik and Caddy forward these headers by default. If the proxy rewrites `Host`, SnugRead answers
`403 Forbidden`: add that name to `SNUGREAD_EXTRA_HOSTS` or fix the proxy.

### Small servers

By default, plan for 2 GB of memory: each kind of background job has its own process, and an import uses all of
them. With 512 MB, set `SNUGREAD_LOW_MEMORY=true` in `.env` next to `docker-compose.yml`, then
`docker compose up -d`.

Background jobs then run inside the web process, with two workers: one for quick jobs (live updates,
thumbnails), one for everything else, one book at a time. What it costs:

- pages are slower while books are imported (about 90 ms instead of 65 ms in our tests), the same otherwise;
- `JOB_CONCURRENCY` has no effect, and `WEB_CONCURRENCY` must stay at `1`;
- a job that runs out of memory restarts the whole container instead of one worker.

Very large books, text recognition of scanned PDFs and the conversion of MOBI files can need more than 512 MB for a
moment: give the container 1 GB, or some swap, if it restarts during an import.

### Run a public demo

`SNUGREAD_DEMO=true` adds **Try the demo** to the sign-in page. Each visitor gets a member account of their own, without
signing up; it is deleted with its reading after 24 hours. Visitors share nothing with each other, and only admins add
files. Use it on an instance made for that, never on your own library: every book in it is open to anyone.

- Finish the first-run setup, which creates the admin account, before you open the instance to the public.
- Put books that you may give away in an external folder, mounted read-only.
- Leave email and the language models off.
- The proxy must send `X-Forwarded-For`: an address can open 10 accounts an hour.
- Set `MAX_REQUEST_BODY=1048576`, or the same limit in your proxy: nobody but you sends files.
- Database snapshots are off in this mode, so that a deleted account is really gone. Do not turn Litestream on.

## Configuration

Everything is configured through environment variables, set in `docker-compose.yml` or an `.env` file next
to it. All are optional.

| Variable | Default | Purpose |
| --- | --- | --- |
| `SNUGREAD_URL` | none | Public address, e.g. `https://books.example.com` (scheme, host and optional port, no path). Used for links in emails, the default sender and the API documentation; requests for other hosts are then refused, and an `https` address turns on HSTS and secure cookies. See [Run on your own domain](#run-on-your-own-domain). Required when `SMTP_ADDRESS` is set. |
| `SNUGREAD_EXTRA_HOSTS` | none | Comma-separated extra host names to answer for when `SNUGREAD_URL` is set, e.g. `nas.local`. |
| `SNUGREAD_PORT` | `3000` | Host port used by `docker-compose.yml`. |
| `SECRET_KEY_BASE` | generated | Generated and stored in the volume on first boot. Set one with `openssl rand -hex 64` to manage it yourself. |
| `SNUGREAD_LIBRARY_ROOT` | `/rails/storage/library` | Folder holding managed libraries. |
| `SNUGREAD_EXTERNAL_ROOTS` | `/books` | Colon-separated folders external libraries may live in. |
| `SNUGREAD_IMAGES_PATH` | `/rails/storage/images` | Covers and thumbnails (disposable). |
| `SNUGREAD_BACKUP_PATH` | `/rails/storage/backups` | Backup root for database snapshots and original files. |
| `SNUGREAD_DB_BACKUP_KEEP` | `14` | Number of daily database snapshots to keep. |
| `SNUGREAD_DEMO` | `false` | `true` makes this a public demo: anyone gets a member account without signing up, deleted after 24 hours. See [Run a public demo](#run-a-public-demo). |
| `SNUGREAD_TRASH_DAYS` | `30` | Days a deleted book stays in the trash before its file is deleted for good. |
| `SNUGREAD_MAX_UPLOAD_SIZE` | `524288000` | Largest book file accepted by the web upload, in bytes (500 MB). Files are sent in 8 MB chunks, so a reverse proxy (or Thruster's `MAX_REQUEST_BODY`) only has to accept requests of that size; without JavaScript, whole files are sent in one request. |
| `SNUGREAD_COMIC_CACHE_MAX_MB` | `2048` | Size cap of the extracted comic pages cache. |
| `SNUGREAD_READABLE_CACHE_MAX_MB` | `2048` | Size cap of the cache of books converted for native clients (CBR to CBZ, MOBI and AZW3 to EPUB). |
| `SNUGREAD_WATCH` | `true` | Set to `false` to disable the folder watcher. |
| `SNUGREAD_WATCH_POLLING` | `false` | Set to `true` to watch libraries by polling instead of filesystem events (network mounts). |
| `SNUGREAD_AUTO_ENRICH` | `true` | Completes missing metadata (authors, description, cover, publisher...) automatically after each import, from [Open Library](https://openlibrary.org), [Google Books](https://books.google.com) and the [BnF catalogue](https://catalogue.bnf.fr) (strong on French books and comics). Comics without author are looked up by series and title. Files of managed libraries are organized once the lookup is done. The title, author, series and ISBN of each book are sent to these services: set to `false` to keep everything on your server; admins can still click "Find missing metadata" on a book page. |
| `GOOGLE_BOOKS_API_KEY` | none | Optional Google Books API key; without it, requests are keyless. Recommended with automatic enrichment: the shared keyless quota is often exhausted. A provider that answers "too many requests" or fails is skipped for a while (its `Retry-After`, else 15 minutes) and the other providers still complete the book. |
| `OLLAMA_URL` | none | Optional, for AI identification and the reading assistant on your own hardware: the URL of an [Ollama](https://ollama.com) server, e.g. `http://ollama:11434`. Takes precedence over `ANTHROPIC_API_KEY`. Nothing leaves your network. |
| `OLLAMA_MODEL` | `gemma3` | The Ollama model to ask. For AI identification it must read images (a vision model such as `gemma3`, `qwen2.5vl` or `llama3.2-vision`); pull it first with `ollama pull`. |
| `OLLAMA_EMBED_MODEL` | none | Optional, for search by meaning and the library map: an embedding model of the server at `OLLAMA_URL`. Recommended: `embeddinggemma:300m-qat-q8_0` (338 MB, about 700 MB of memory while it runs, one hundred languages); pull it first with `ollama pull`. An admin then turns on the reading assistant under **Settings**. See [Privacy](#privacy) and [how it was chosen](docs/decisions/0011-search-by-meaning.md). |
| `ANTHROPIC_API_KEY` | none | Optional, for AI identification and the reading assistant with Claude Haiku (Anthropic). **Privacy:** for each book it identifies, SnugRead sends Anthropic up to four images it renders itself (the cover, and the first pages of comics and PDFs, at most 1024 px), the file name and the current metadata. Never the file, never its text. The reading assistant does send text, and needs a confirmation of its own: see [Privacy](#privacy). |
| `SNUGREAD_TRANSCRIBE_URL` | none | Optional, to follow audiobooks sentence by sentence: the address of a transcription server that speaks the OpenAI protocol, with or without `/v1`, e.g. `http://whisper:8000`. See [Audiobooks](#audiobooks). |
| `SNUGREAD_TRANSCRIBE_MODEL` / `SNUGREAD_TRANSCRIBE_KEY` | `whisper-1` / none | Model name and key, when that server needs them. |
| `LITESTREAM_REPLICA_BUCKET` | none | Enables continuous SQLite replication to this S3 bucket. |
| `LITESTREAM_ACCESS_KEY_ID` / `LITESTREAM_SECRET_ACCESS_KEY` | none | Credentials for the replica bucket. |
| `SNUGREAD_HOST` / `SNUGREAD_PROTOCOL` | none / `https` | Deprecated, use `SNUGREAD_URL`. Still used for links when `SNUGREAD_URL` is not set, without restricting hosts or enforcing HTTPS. |
| `RAILS_LOG_LEVEL` | `info` | Log level. |
| `JOB_CONCURRENCY` | `1` | Number of worker processes for quick background jobs (live updates, thumbnails, organizing). Analysis, metadata lookups and search indexing each run in a worker process of their own. |
| `SNUGREAD_ANALYSIS_THREADS` | `2` | Books analyzed at the same time (whole-file work: analysis, scans, comic page hashes, repairs). Keep it at most `RAILS_MAX_THREADS`. Analysis and search indexing wait while books are being uploaded. |
| `SNUGREAD_LOW_MEMORY` | `false` | `true` on a small server: background jobs run inside the web process, two at a time at most. See [Small servers](#small-servers). |
| `SNUGREAD_JOBS_NICE` | `10` | CPU niceness of background workers and the tools they run, so web pages stay fast during an import. `0` turns it off. |
| `SNUGREAD_SLOW_TRANSACTION_MS` | `1000` | Logs every database transaction longer than this, with the job or page that ran it (`database is locked` errors start with one). `0` turns it off. |
| `HTTP_READ_TIMEOUT` / `HTTP_WRITE_TIMEOUT` | `3600` | Longest time, in seconds, Thruster gives a request to arrive and its answer to leave. Low values cut large books on a slow network or disk. |
| `RAILS_MAX_THREADS` | `3` | Threads per process (web server and database pool). |
| `WEB_CONCURRENCY` | `1` | Number of web server worker processes. |

### Audiobooks

An audiobook is an M4B file, or a folder with MP3 files (also in folders named `CD 1`, `CD 2`...), in the folder of any library,
read-only ones included. The scan finds it, then an admin opens the page of the book, **Attach an audiobook**.
EPUB, MOBI and AZW3 books can have one. Protected files (AAX, or MP4 with DRM) cannot be played.

The page follows from the chapters: the place inside a chapter is an estimate, and the player says so. To follow sentence
by sentence, run a transcription server that speaks the OpenAI protocol and returns the times of its segments (whisper.cpp,
faster-whisper servers and others do), set `SNUGREAD_TRANSCRIBE_URL`, allow it under **Settings**, then click **Match sentence by
sentence** on the page of the book. It runs in the background, one book at a time, and can be stopped. With a graphics card
an hour of audio takes a few minutes; without one it can take as long as the audio lasts.
How it works: [decision 0012](docs/decisions/0012-book-and-audiobook.md).

### Dictionaries

SnugRead ships no dictionary. Drop [StarDict](https://en.wikipedia.org/wiki/StarDict) dictionaries, unpacked, in
`dictionaries/` of the storage volume (`/rails/storage/dictionaries`), one folder each, and readers can look
a selected word up without leaving the page. No restart is needed: a new dictionary is prepared in the background
the next time a book or the **Settings** page is opened. Settings lists the dictionaries found and says what is
wrong with the ones it cannot use.

```
storage/dictionaries/
  en/my-english-dictionary/my-english-dictionary.ifo   used for books in English
                          /my-english-dictionary.idx
                          /my-english-dictionary.dict.dz
  my-other-dictionary/...                              used for every book
```

A first folder named after a language code keeps a dictionary for the books in that language, and lets inflected
words find their entry ("studies" finds "study"). The files are only read. The word index lives in
`cache/dictionaries/` and is disposable.

### Privacy

Everything runs on your server unless you enable a feature that needs a remote service.

- **Barcode, OCR and cover matching** of local identification read the files on your server. Cover
  matching compares your cover with the covers of editions returned by the Google Books lookup.
- **Catalogue lookups** (on unless `SNUGREAD_AUTO_ENRICH=false`, also run by "Find missing metadata"):
  the title, authors, series and ISBN of a book are sent to Open Library, Google Books and the BnF.
  No file and no text from the book.
- **Wiktionary** (off by default, an admin turns it on under **Settings**): when no dictionary of the server knows
  a word a reader looks up, that word is sent to Wiktionary. Never the reader, the book or the passage around it.
- **AI identification** (off by default, an admin turns it on under **Settings** once a backend is
  configured): for each book it identifies, SnugRead sends at most four images it renders itself (the
  cover, plus the first pages of comics and PDFs; JPEG, at most 1024 px, metadata stripped), the file's
  path in the library and the book's current metadata. Never the file, never any text from it. With
  `OLLAMA_URL` those go to your own Ollama server and nothing leaves your network. With
  `ANTHROPIC_API_KEY` they go to Anthropic. Only books that local identification and the catalogues
  could not name are sent.
- **Reading assistant** (off by default, an admin turns it on under **Settings** once a backend is
  configured): when a reader asks for a recap or who a character is, the text of that book up to their
  position is sent, a part at a time. With `OLLAMA_URL` it goes to your own Ollama server and nothing leaves
  your network. With `ANTHROPIC_API_KEY` it goes to Anthropic, and an admin has to confirm that separately.
  Nothing is sent until a reader asks, and never a page they have not reached.
- **Audiobook transcription** (off by default, an admin allows the server set in `SNUGREAD_TRANSCRIBE_URL` under
  **Settings**, then starts it book by book): the audio is sent a few minutes at a time, with its language and without the title,
  the file name or the text of the book. Whether it leaves your network depends on where that server is.
- **Search by meaning and the library map** (with the reading assistant on and `OLLAMA_EMBED_MODEL` set): the title,
  authors, description, subjects and first page of every book, the chapters somebody has read, and what readers search
  for go to your own Ollama server. There is no cloud option. The result, a list of numbers per text, stays in the
  database. A reader is only ever shown the pages they have read themselves.

### Email

Email is optional. Without `SMTP_ADDRESS`, the sign-in link, "Forgot your password?" and
"Email the invitation" are hidden (invitation links stay copy-only).

| Variable | Required | Description |
| --- | --- | --- |
| `SMTP_ADDRESS` | To enable email | SMTP server host. |
| `SMTP_PORT` | No | Default `587`. |
| `SMTP_USERNAME` / `SMTP_PASSWORD` | Usually | SMTP credentials. |
| `SMTP_AUTHENTICATION` | No | `plain` (default), `login` or `cram_md5`. |
| `SMTP_ENABLE_STARTTLS` | No | Default `true`. |
| `SNUGREAD_URL` | With SMTP | Public address used in email links, e.g. `https://books.example.com`. The app refuses to boot without it (or the deprecated `SNUGREAD_HOST`) when `SMTP_ADDRESS` is set. |
| `MAILER_FROM` | No | Sender. Default `SnugRead <noreply@` + the host of `SNUGREAD_URL` + `>`. |

Sample for a transactional relay:

```yaml
SMTP_ADDRESS: smtp.example.com
SMTP_USERNAME: apikey
SMTP_PASSWORD: change-me
SNUGREAD_URL: https://books.example.com
```

## Libraries

A library is a named set of books bound to one folder. Admins manage them under **Libraries**.

- **Managed**: SnugRead creates the folder in `SNUGREAD_LIBRARY_ROOT` and receives uploads there.
- **External**: an existing folder, such as a NAS share, mounted into the container. It must be inside
  one of the `SNUGREAD_EXTERNAL_ROOTS` and is read-only unless an admin enables writing.

Mount the folder in `docker-compose.yml` (a commented example is included):

```yaml
volumes:
  - /srv/books:/books:ro
```

Keep `:ro` unless you want SnugRead to rename, move or rewrite files: it makes the folder read-only
at the mount level, so nothing can be changed even by mistake. To allow writing, drop `:ro`, make the
folder writable by the container user (set `user: "UID:GID"` on the service, or `chown`/`chmod` the
folder), then enable writing on the library. Originals are backed up before any change.

A library folder cannot be inside the backup root, `storage/images` or `storage/cache`, and two
libraries cannot overlap. Removing a library never deletes files.

### Folder watching

SnugRead watches library folders: files added, changed, moved or deleted are picked up within seconds
(after a 5 second debounce) with no manual import. The watcher runs inside the web process, one per
container. As a safety net, every library is also rescanned every hour, and admins can click
**Rescan** on a library at any time. The library page refreshes by itself when a scan finishes.

- Filesystem events do not cross network mounts (NFS, SMB) or Docker Desktop bind mounts. Set
  `SNUGREAD_WATCH_POLLING=true` to poll instead, or rely on the hourly rescan.
- On Linux, a large library can exceed the inotify limit. The watcher then logs an error and stops,
  and the hourly rescan takes over. Raise the limit on the host, for example
  `sudo sysctl fs.inotify.max_user_watches=524288`.
- `SNUGREAD_WATCH=false` turns the watcher off; the hourly rescan and the Rescan button still work.

## Backups

Two safety nets, for precious data only (the primary database and original book files):

- A database snapshot every day at 3am, verified, the newest `SNUGREAD_DB_BACKUP_KEEP` kept.
- Originals are copied to the backup root before any change (metadata write-back, EPUB repair). Deleted
  books are moved there too, as the trash, and purged after `SNUGREAD_TRASH_DAYS` days.

Back up the whole `/rails/storage` volume, plus your external book folders. Optional continuous
replication of the SQLite databases uses Litestream (`LITESTREAM_*` variables). Restore procedures and the
rake tasks are in [docs/backups.md](docs/backups.md).

## API

REST JSON API under `/api/v1`: server identifier, limits and features (`/api/v1/server`, no token needed), book list (paginated, `updated_since` for incremental sync), download
([converted](docs/decisions/0003-readable-files.md) from CBR, MOBI and AZW3 when a native client needs it), cover, reading progress (Readium Locator format), bookmarks, highlights, read status, collections, reading lists,
series, authors, smart shelves, search in the books, closest books, library map, book filters, saved filters, a suggestion for tonight, reading times, reading statistics, story so far and characters, shared notes and stopping points, highlight search and export, highlights that come back, KOReader sync, account, API tokens, duplicated pages of comics, upload, and for admins
metadata editing, the history and verified state of a book, library care (duplicates, reviews, problem files, repairs, bulk operations) and administration. Create a token in your account settings under API
tokens and send it as `Authorization: Bearer <token>`. A native client gets its own token by signing in with
a password or a [magic link](docs/decisions/0002-native-sign-in.md). Interactive OpenAPI documentation, generated from
the specs, is served at `/api-docs`.

## Development

Requirements: Ruby (see `.ruby-version`), Node.js (see `.node-version`), Yarn, plus `libvips`, `poppler-utils`,
`qpdf` (PDF repair) and `libarchive-tools` for image and PDF processing, and Python 3 (standard library only) to
convert MOBI and AZW3 books for native clients. Optional: `zbar` (`zbarimg`) and
`tesseract` with its French and English data identify books without ISBN offline, from the back-cover barcode
and scanned pages (`brew install zbar tesseract tesseract-lang`, or `apt install zbar-tools tesseract-ocr-fra`);
a missing tool only skips its step. The Docker image ships them; together they add about 64 MB to it
(uncompressed), so a self-built image can drop them if you do not need identification from scans.

```sh
bin/setup      # install dependencies, prepare the database, start the server
bin/dev        # start the app with CSS/JS watchers
bin/rspec      # run the test suite
bin/ci         # run the full CI locally (lint, security, tests)
```

Sample data for development:

```sh
bin/rails dev:sample_library     # ~40 generated books (EPUB, PDF, CBZ, a corrupt file)
bin/rails dev:download_samples   # ~20 public-domain books (LARGE=1 adds a large comic)
```

Other maintenance tasks: `bin/rails snugread:search:rebuild` (rebuild the full-text index) and
`bin/rails snugread:duplicates:rebuild`. The generated OpenAPI file is refreshed with
`bin/rails rswag:specs:swaggerize`.

Performance checks, not run in CI: `bin/rails perf:seed perf:pages` times the main pages on a generated
library (`BOOKS`, `BODY_WORDS`, `RUNS`, `SLOW_MS`; see `lib/tasks/perf.rake` for a production-like run on
a separate database), and `script/perf/generate_books` with `script/perf/import_latency` measure how
responsive a running instance stays during an import.

## Contributing

Contributions are welcome! Read [CONTRIBUTING.md](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md) before opening an issue or a pull request. In short: follow Rails
conventions, prefer well-maintained libraries over custom code, write RSpec tests, build UI with the design
system in [docs/design-system](docs/design-system), and keep everything in the repository in English. The
V1 scope is described in [docs/v1.md](docs/v1.md).

## Security

See [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

[AGPL-3.0](LICENSE)

The phone frame in the screenshots comes from the
[Android device art](https://developer.android.com/distribute/marketing-tools/device-art-generator) by Google,
[CC BY 2.5](https://creativecommons.org/licenses/by/2.5/).
