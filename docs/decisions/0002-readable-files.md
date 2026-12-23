# 0002. Files that native clients can read

- Status: accepted
- Date: 2026-12-23

Native reading toolkits (Readium on Android and iOS) open EPUB, PDF and CBZ. They open neither RAR archives (CBR) nor
Kindle files (MOBI, AZW3), which the web reader handles in its own way (0001). The API therefore serves a converted copy
of these three formats. Sizes and dates below were measured or read on 2026-12-23.

## Decision

| Book | File served | Tool |
|---|---|---|
| EPUB, PDF, CBZ | the original | none |
| CBR | CBZ | `bsdtar` and `rubyzip`, both already used by the web comic reader |
| MOBI, AZW3 | EPUB | KindleUnpack, in `vendor/kindleunpack`, run by Python 3 |

## Tools compared for MOBI and AZW3

| | KindleUnpack | libmobi (`mobitool`) | calibre (`ebook-convert`) |
|---|---|---|---|
| License (project: AGPL-3.0) | GPL-3.0, compatible | LGPL-3.0, compatible | GPL-3.0, compatible |
| Last commit / release | 2026-05-21 / 2020-12 | 2024-10-29 / 2024-06 | daily / 2026-12-18 |
| Debian 13 package | none (plain Python scripts, no dependency) | `libmobi-tools`, amd64 and arm64 | `calibre`, amd64 and arm64 |
| Size added, uncompressed | 36 MB arm64, 35 MB amd64 (Python 3), 0.4 MB of scripts | 0.5 MB | 995 MB |
| Size added to the download | about 12 MB | not measured | not measured |
| Language that parses the hostile file | Python, memory safe | C, 21 past CVEs, none open in Debian | Python and C |
| AZW3 (KF8) output | EPUB | EPUB | EPUB |
| MOBI 6 output | HTML, package and table of contents, not packed | EPUB, but its page is not namespace-valid XML | EPUB |

- **KindleUnpack** is the only one that passes every rule: maintained in the last 12 months, compatible, small.
- **libmobi** is the smallest, but upstream has been quiet for more than 12 months, and it is C code reading untrusted files.
- **calibre** gives the best conversions and would double the size of the image.
- Not candidates: pandoc does not read MOBI; `foliate-js` (the web reader) needs a browser DOM and does not write files; the
  `mobi` package on PyPI wraps an older KindleUnpack and has had no release since 2025-09.

KindleUnpack has no recent release and no package, so its `lib/` folder is copied unmodified at a pinned commit. This keeps
Docker, CI and development identical and needs no download at build time. It is updated by copying a newer commit.

Our own code only packs its output (`Epub::MobiConverter`): it adds what is missing around MOBI 6 pages, and rewrites pages
that are not well-formed XML, because native readers refuse them. On two Project Gutenberg files, EPUBCheck reports no fatal
error; the errors left are markup that the source book already had, such as HTML5 tags in an EPUB 2 file. A conversion takes
about 0.2 s for a short novel.

## Conversion of untrusted files

- Arguments are passed as an array, never through a shell. The Python process gets no variable of the application environment.
- Limits: 120 s, 2 GB of memory (Linux), 500 MB per file and in total for an EPUB; 300 s and 4 GB for a comic archive.
- Output, and the pages extracted from a CBR, go to a temporary directory of `storage/cache/readable/`; the file appears there, renamed, once complete.
- DRM is detected before the tool runs and reported (`drm_protected`). It is never removed.
- The book file is only read.

## API

- `format`, `checksum`, `file_size` and `download_url` of a book still describe the original file.
- `readable_format` tells which format a native client gets, and `readable_file_url` where to ask for it. Both only depend on the
  format of the book. The state of the conversion is not part of the book, so a conversion never makes a book look changed to
  incremental sync.
- `GET readable_file` gives the state, `POST` asks for the conversion and `GET readable_file/download` sends the file.
- Conversion happens on request, not at import: converting a whole library would double its size on disk.
- `status` is `not_converted`, `pending`, `ready` or `failed`, with an `error` in the last case. A conversion lost with its worker
  stays `pending`; repeating the `POST` starts it again after 15 minutes.
- Converted files are disposable. A cleanup, daily and after each conversion, deletes those not downloaded for 7
  days, then the least recently used above `SNUGREAD_READABLE_CACHE_MAX_MB`, never the one just converted. A client that
  wants many books converts and downloads them a few at a time. Each book has its own converted file, even when two sources
  are identical. The same input normally gives the same bytes. The exception is an AZW3 with obfuscated
  fonts, whose identifier is random. `source_checksum` is the value that tells whether the book changed.

## Reading positions

Progress belongs to the book, not to a file: the web reader opens the original, a native client the converted copy, and both read
and write the same locator (0001, section 4).

- **Comics: exact.** The CBZ has the same pages in the same order as the web reader. Entries are renamed `0001.jpg`, `0002.jpg`...
  because native readers sort them by plain name (`page10` before `page2`). `locations.position` is the page number on both sides.
  `href` differs (the original entry name on the web), so clients must resume from `position`.
- **MOBI and AZW3: approximate.** `locations.totalProgression` is the only shared field. Each engine computes it from its own measure
  of the text, so a position can move by a few pages when switching between the web and a native client. `href`, `position`
  and `cfi` describe one file only: a client must ignore an `href` it does not know (`section/12` on the web).
- A MOBI 6 book is a single page in the EPUB, so `progression` and `totalProgression` are nearly equal there.
- Highlights made on the web in a MOBI or AZW3 book use a CFI of the original and cannot be placed exactly in the converted EPUB.
