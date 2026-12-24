# 0001. Web reader libraries, comic path and locator format

- Status: accepted
- Date: 2026-12-19
- Issue: #40 (spike). Consumers: #41 (EPUB/MOBI/AZW3 reader), #42 (PDF reader), #43 (comic reader), #44 (progress sync), #46 (bookmarks), #47 (annotations).

Numbers below were measured during the spike (esbuild 0.28, `--minify`, `--format=esm`) or read from the GitHub and npm APIs on 2026-12-19. Cells marked "not verified" were not tested.

## Decision in one page

| Format | Engine | Where the bytes are read |
|---|---|---|
| EPUB 2/3 (reflowable and fixed-layout), MOBI, AZW3/KF8 | `foliate-js` (pinned git SHA) | Browser fetches the whole file as a Blob |
| PDF | `pdfjs-dist` used directly (own thin viewer), not through foliate-js | Browser streams it with HTTP Range requests |
| CBZ and CBR | Plain `<img>` pages served by Rails, one page per request | Server (rubyzip for CBZ, `bsdtar` for CBR) |

- CBR tool: `bsdtar` from Debian package `libarchive-tools` (already decided in #21).
- Locator: Readium Locator JSON with one non-Readium key, `locations.cfi`, for EPUB/MOBI/AZW3 precision. `totalProgression` is the only field every client must be able to read and write.
- Highlights (#47) are EPUB/MOBI/AZW3 only. PDF and comics are excluded in V1.
- Reader bundle: separate esbuild entry points, loaded only on the reader pages. No code splitting (Propshaft digests break relative chunk imports).

## 1. Candidates compared

| | foliate-js | pdfjs-dist (direct) | epub.js | Readium ts-toolkit (`@readium/navigator`) |
|---|---|---|---|---|
| Format coverage | EPUB 2/3 incl. fixed-layout, MOBI, AZW3/KF8, FB2, CBZ; PDF is "experimental" and needs PDF.js | PDF only | EPUB only | EPUB and Readium web publications. No MOBI/AZW3 (not verified for PDF) |
| Maintenance (2026-12-19) | Last commit 2026-05-01 (`78914ae`), 79 open issues, MIT, not archived | Release 6.5.438 on 2026-11-01, pushed today, 440 open issues, Apache-2.0 | Last GitHub release v0.3.88 (2020-07), npm 0.3.93 (2023-09), 520 open issues. Effectively unmaintained | navigator 2.19.1 released 2026-12-18, 74 open issues, BSD-3-Clause |
| License | MIT | Apache-2.0 | BSD-2-Clause | BSD-3-Clause |
| Bundle size (min / gzip) | `view.js` without PDF: 148 KB / 55 KB. With its vendored PDF.js inlined: 556 KB / 175 KB | Core `pdf.min.mjs` 443 KB / 134 KB, plus worker 1.27 MB / 380 KB | 6.4 MB unpacked on npm (not measured bundled) | not measured |
| esbuild compatibility | Works, with one caveat for PDF (see section 7) | Works. Worker is a separate entry point | not verified | not verified |
| Annotation / selection API | `Overlayer` (SVG overlay: highlight, underline, squiggly, outline), `create-overlay` / `draw-annotation` / `show-annotation` events, `addAnnotation` / `deleteAnnotation`, CFI helpers (`fromRange`, `toRange`) | None built in. Text selection works on the text layer, no persistence | CFI + annotations API (older) | Decorations API (not verified) |
| Accessibility | Book content is real DOM in an iframe, so screen readers and text selection work. No built-in UI, we build keyboard controls. TTS helper exists | PDF.js `TextLayer` gives selectable text for screen readers. Page canvases are not accessible on their own | DOM in iframe | DOM in iframe |

How foliate-js is pinned (it is not on npm):

```json
"foliate-js": "github:johnfactotum/foliate-js#78914aef4466eb960965702401634c2cb348e9b1"
```

Verified: `npm i` resolves it, the package `exports` map is `"./*.js"` so `import "foliate-js/view.js"` works, and the lockfile records the commit. The Docker build stage already installs `git`. Vendoring under `vendor/javascript/` was rejected because we would also carry its 10 MB `vendor/pdfjs/` copy for no benefit. Bump the SHA deliberately, one PR, with the reader specs green.

### PDF: PDF.js directly, not through foliate-js

- foliate-js marks its PDF adapter "highly experimental".
- Its `pdf.js` hard-codes `workerSrc`, `cMapUrl` and `standardFontDataUrl` from `import.meta.url`. After bundling, those point inside the bundle URL and the worker 404s. Fixing it means patching the library.
- It ships its own older vendored PDF.js (`vendor/pdfjs/pdf.mjs`) next to `pdfjs-dist`.
- V1 has no PDF annotations, so the one thing foliate adds (shared overlay API) is not needed.

`#42` therefore builds a small Stimulus-driven viewer on `pdfjs-dist` (`getDocument({ url, rangeChunkSize })`, canvas per page, `TextLayer`, lazy render of visible pages). The reader events and locator stay identical to the other readers.

### Rejected

- `epub.js`: no release since 2020/2023, 520 open issues, no MOBI. Fails the maintenance rule in `CLAUDE.md`.
- Readium `ts-toolkit`: well maintained, but no MOBI/AZW3, and it expects a Readium web-publication manifest, so we would build a manifest server for each book. Revisit if foliate-js stops being maintained. The locator format below was chosen so that a switch does not invalidate stored progress.

## 2. CBR path

Browsers cannot read RAR, so extraction is server-side.

| Tool | RAR5 | License / Docker | Verdict |
|---|---|---|---|
| `bsdtar` (`libarchive-tools`) | Yes, libarchive reads RAR5 since 3.4 (Debian trixie ships 3.7.x) and RAR4 | BSD-2-Clause, Debian main | **Chosen**. #21 already picked it for metadata, so one tool for listing, cover and page serving |
| `unar` / `lsar` | Yes | LGPL-2.1+, Debian main | Works, but adds a second tool next to bsdtar |
| `unrar` | Yes | Non-free license (forbids building a competing RAR compressor), only in Debian `non-free` | Rejected: cannot ship in a public Docker image from `main` |

Docker: add `libarchive-tools` to the runtime `apt-get install` of the `base` stage in the `Dockerfile` (the issue #21 does it, this decision only confirms the package name) and to the CI `apt-get install` step. RAR5 behavior is not exercised in this spike (no RAR writer available); #21 commits a small CBR fixture that proves it, and #43 reuses it.

Security: `bsdtar` strips leading `/` and refuses `..` path components and symlinks escaping the target unless `-P` is passed (`man bsdtar`). Rules for the implementation:

- Call with an argument array and `--` before entry names, never through a shell, 60 s timeout.
- Never pass `-P`. Add `--no-same-owner --no-same-permissions` when extracting to disk.
- Only ever extract to a directory created for that book under `storage/cache/`.
- Resolve the final path and check it starts with the target directory before serving.
- Serve entries only if their name matches the page list computed at analysis time (natural-sorted image entries), never an arbitrary user-supplied entry name. Pages are addressed by index (`/pages/12`), not by name.

## 3. CBZ path

**Recommendation: server-side page serving for both CBZ and CBR, implemented once in #43.**

- Rails exposes `GET /books/:book_id/pages/:index` (1-based) returning the image bytes with the right `Content-Type` and `Cache-Control: private, max-age=31536000, immutable` keyed on the book checksum.
- Page list (natural sort, junk and non-image entries filtered, `ComicInfo.xml` ignored) comes from `Extractors::ComicArchive` (#21), the same code path for both formats. CBZ reads one entry with `rubyzip` (3.7.1, already in `Gemfile.lock` as a transitive dependency; add it explicitly to the `Gemfile`). CBR reads one entry with `bsdtar -xOf`.
- Client-side CBZ through foliate-js `comic-book.js` was rejected: `makeBook(url)` downloads the whole archive into a `Blob` first. A 500 MB comic means 500 MB of browser memory and a long wait before page 1.
- Foliate's `comic-book.js` is therefore not used. The comic reader is a plain image viewer (preload next 2 pages, `<img>` with `alt` text "Page N of M", RTL when `ComicInfo` says manga).
- Solid RAR: reading entry N from a solid archive forces libarchive to decode everything before it, so a per-page `bsdtar -xOf` is O(N). Rule: on first page request of a CBR, extract the whole archive once into `storage/cache/comics/<checksum>/` (one `bsdtar -xf` run, 60 s timeout raised to a configurable value for big files), then serve pages from disk. A job can pre-warm the cache after import. Non-solid RAR and CBZ may be served directly without extraction. The cache is disposable (`storage/cache/` rules in `CLAUDE.md`).

## 4. Locator format

Readium Locator, stored as-is in `reading_progresses.locator`, `bookmarks.locator` and `annotations.locator` (JSON).

```
{
  "href":  string,                       // resource inside the book, see per-family rules
  "type":  string,                       // media type of the resource
  "title": string,                       // optional: chapter / page label at that point
  "locations": {
    "progression":      0.0..1.0,        // inside the resource
    "totalProgression": 0.0..1.0,        // inside the whole book. THE interoperable field
    "position":         integer >= 1,    // page-like index, see below
    "fragments":        [string],        // URI fragments ("page=12")
    "cfi":              string           // web only, EPUB/MOBI/AZW3 (non-Readium extra key)
  },
  "text": { "before": string, "highlight": string, "after": string }  // optional
}
```

Rules:

- Required for a valid locator (#44 validation): `href` or `locations`, serialized size at most 10 KB (32 KB for a highlight). For progress and bookmarks, the server also rejects a key listed above whose value has another type (null is accepted). Clients must tolerate missing optional keys and unknown keys (Readium toolkits keep unknown `locations` keys as `otherLocations`).
- `totalProgression` is always written. It is the cross-device and cross-version fallback.
- `position` is a convenience for display ("page 57"). It is not comparable across engines: foliate-js counts 1500-byte locations of section text, Readium counts 1024-byte positions of the archive. Never compare it between clients.
- `cfi` is a full EPUB CFI as produced by foliate-js (`view.getCFI(index, range)`), including the spine step. Native clients ignore it. Readium has no CFI resolver in its navigators, so keeping it in a separate key costs nothing.
- Resolution order when resuming on the web: `cfi`, then `href` + `progression`, then `totalProgression`, then the start (matches #44).

### 4.1 Reflowable: EPUB, MOBI, AZW3

foliate-js emits a `relocate` event with `cfi`, the current spine `index`, the in-section `fraction` (renderer event) and overall progress `fraction` plus `location.{current,total}` (view event). Mapping:

| Locator field | Source |
|---|---|
| `href` | `book.sections[index].id`. For EPUB this is the manifest `href` resolved to a path inside the archive (no leading `/`; consumers strip one if a native client sends it). For MOBI/AZW3 sections have no hrefs, `id` is the 0-based section index, so `href` = `"section/<index>"` |
| `type` | `application/xhtml+xml` (EPUB), `text/html` (MOBI/AZW3) |
| `title` | `tocItem?.label` |
| `locations.progression` | renderer `relocate` `fraction` (inside section) |
| `locations.totalProgression` | view `relocate` `fraction` (0..1, reaches 1.0 on the last page) |
| `locations.position` | `location.current + 1` |
| `locations.cfi` | `cfi` from the view `relocate` event |

```json
{
  "href": "OEBPS/chapter03.xhtml",
  "type": "application/xhtml+xml",
  "title": "Chapter 3. The Storm",
  "locations": {
    "progression": 0.42,
    "totalProgression": 0.2871,
    "position": 57,
    "cfi": "epubcfi(/6/14!/4/2/18/1:35)"
  },
  "text": { "before": "The wind rose and ", "highlight": "the", "after": " sea began to" }
}
```

MOBI / AZW3 example (`cfi` uses foliate's synthetic spine step, `/6/<2*(index+1)>`):

```json
{
  "href": "section/12",
  "type": "text/html",
  "title": "Chapter 12",
  "locations": {
    "progression": 0.1,
    "totalProgression": 0.5304,
    "position": 212,
    "cfi": "epubcfi(/6/26!/4/2/6/1:120)"
  }
}
```

Restoring in foliate-js: `view.goTo(cfi)` for `cfi`; `view.renderer.goTo({ index, anchor: progression })` for the section fallback (`index` found by matching `href` against `book.sections[].id`; `anchor` accepts a 0..1 number); `view.goTo({ fraction: totalProgression })` for the last fallback.

### 4.2 PDF

```json
{
  "href": "publication.pdf",
  "type": "application/pdf",
  "locations": {
    "progression": 0,
    "totalProgression": 0.1346,
    "position": 15,
    "fragments": ["page=15"]
  }
}
```

- `position` is the 1-based page, `fragments` is `["page=N"]` (PDF open-parameter syntax, also what Readium uses). `href` is the constant `publication.pdf` (a book file name can change when a library is reorganized).
- `totalProgression = (position - 1) / (pageCount - 1)`, and `0` for a one-page document, so page 1 is 0.0 and the last page is exactly 1.0. `progression` is the vertical scroll offset in the page if the viewer scrolls continuously, else `0`.
- Restoring: `fragments[0]` page, else `round(totalProgression * (pageCount - 1)) + 1`.

### 4.3 Comics (CBZ, CBR)

```json
{
  "href": "page-014.jpg",
  "type": "image/jpeg",
  "locations": {
    "progression": 0,
    "totalProgression": 0.3714,
    "position": 14
  }
}
```

- `position` is the 1-based index in the natural-sorted page list from `Extractors::ComicArchive`. `href` is the archive entry name of that page (Readium comics use the entry path as href), `type` its image media type.
- `totalProgression = (last visible page - 1) / (pageCount - 1)`, and `0` for a comic of one page: the formula of PDF, on the last page shown. The first page is 0.0 when it is alone on screen, and the last page is exactly 1.0. Restoring: find the entry by `href`; if absent (archive changed), use `position`; if out of range, use `totalProgression`.
- Spreads and reading direction are display settings (`ComicSetting`, #160), not part of the locator: changing them never moves the reader. With two pages on screen, `position` is one of them (the web reader writes the page that was navigated to) and `totalProgression` counts the last one, so the last pair finishes the book. In the scroll layout, both count the page in the middle of the screen, or the last page once the strip is at its end.
- `progression` is 0, except in the scroll layout: how far down the page (0 to 1) the middle of the screen is. Clients that show whole pages ignore it.

### 4.4 Highlight ranges (annotations, #47)

`annotations.locator` is a locator whose `cfi` is a CFI **range** and whose `text` holds the selected text with context for re-anchoring:

```json
{
  "href": "OEBPS/chapter03.xhtml",
  "type": "application/xhtml+xml",
  "title": "Chapter 3. The Storm",
  "locations": {
    "progression": 0.42,
    "totalProgression": 0.2871,
    "cfi": "epubcfi(/6/14!/4/2/18,/1:35,/1:52)"
  },
  "text": {
    "before": "The wind rose and ",
    "highlight": "the sea began to",
    "after": " roar against the rocks."
  }
}
```

`text.before` and `text.after` hold about 200 characters each. Color and note live in separate `annotations` columns (#47), not in the locator.

Native clients have no CFI: they send `href`, `locations.progression` and the same `text`. How a highlight is found by its text, and what clients send and read, is decided in [0004](0004-text-anchor.md).

## 5. API progress payload (#44)

`GET /api/v1/books/:book_id/progress` returns 200 (404 when the book is unknown or the user has no progress):

```json
{
  "book_id": 42,
  "locator": {
    "href": "OEBPS/chapter03.xhtml",
    "type": "application/xhtml+xml",
    "title": "Chapter 3. The Storm",
    "locations": {
      "progression": 0.42,
      "totalProgression": 0.2871,
      "position": 57,
      "cfi": "epubcfi(/6/14!/4/2/18/1:35)"
    }
  },
  "percentage": 0.2871,
  "device_name": "Firefox on macOS",
  "updated_at": "2026-12-19T16:04:12.345Z"
}
```

`PUT /api/v1/books/:book_id/progress` request (the web `PUT /books/:book_id/progress` sends the same body without `device_name`):

```json
{
  "locator": { "href": "OEBPS/chapter03.xhtml", "type": "application/xhtml+xml", "locations": { "progression": 0.42, "totalProgression": 0.2871 } },
  "percentage": 0.2871,
  "device_name": "Pixel 8"
}
```

- Response: 200 with the same shape as `GET`. 422 with the standard error format for invalid payloads.
- `percentage` is `locator.locations.totalProgression`, 0.0 to 1.0, stored with 4 decimals. If `percentage` is omitted the server derives it from `totalProgression`; if neither is present the payload is invalid (422). Clients should send both with the same value.
- `updated_at` is set by the server (ISO 8601 with milliseconds), last write wins. The client never sends it.
- The server stores `locator` verbatim after shape validation. It never rewrites or interprets `cfi`.

Minimum a native client must send for web and native positions to interoperate:

| Format | Required | Optional |
|---|---|---|
| EPUB | `href` (archive path, leading `/` tolerated), `locations.progression`, `locations.totalProgression` | `title`, `position`, `text` |
| MOBI / AZW3 | `href` = `section/<index>` (same index order as foliate-js), `progression`, `totalProgression` | `title`, `text` |
| PDF | `href` = `publication.pdf`, `fragments: ["page=N"]`, `position` = N, `totalProgression` | `progression` |
| Comics | `href` = entry name, `position`, `totalProgression` | `progression` |

A native-written EPUB locator has no `cfi`; the web reader resumes from `href` + `progression`. A web-written locator read by a native client uses `href` + `progression`. This degrades to a section-level position, never to a wrong book.

## 6. Annotations (EPUB, MOBI, AZW3 only)

- Create: the reader listens to the `load` event to attach a `selectionchange` / `mouseup` / `touchend` handler to each section document. On a non-collapsed selection it builds the locator with `CFI.fromRange(range)` joined to the section base CFI (`view.getCFI(index, range)` does both) and `text` from the selection plus context from the section text, then shows the highlight toolbar.
- Draw: on `create-overlay` (fired each time a section is loaded) the reader calls `view.addAnnotation({ value: cfi })` for every stored annotation of that section, and handles `draw-annotation` with `draw(Overlayer.highlight, { color })`. Overlays are SVG on top of the iframe, nothing is injected in the book DOM, and they are redrawn on re-layout.
- Re-anchor after reload: `resolveCFI` + `CFI.toRange` rebuilds the range. If it fails or `range.toString()` differs from `text.highlight`, search by the text ([0004](0004-text-anchor.md)). If nothing matches, show the annotation in the list as "could not be placed" (still readable and deletable).
- File changed (different checksum): all stored CFIs are suspect. Run the same text-based re-anchor for each annotation on first open and store the new CFI when it succeeds. Do not delete annotations that fail.
- PDF and comics: no highlights in V1 (PDF.js text-layer anchoring and image regions are out of scope). The UI hides the highlight actions for those formats. Bookmarks (#46) still work for every format because they only need a locator.

## 7. Bundling with esbuild

Current build: `esbuild app/javascript/*.* --bundle --sourcemap --format=esm --outdir=app/assets/builds --public-path=/assets`. Propshaft 1.3.2 serves `app/assets/builds/` with digested file names.

- **One entry point per reader, no splitting.** Each file in `app/javascript/` is its own bundle, so `app/javascript/reader.js` (foliate-js, reflowable) and `app/javascript/pdf_reader.js` (pdfjs-dist) cost nothing on other pages. Each reader page loads its bundle with `javascript_include_tag "reader", type: "module"` inside `content_for :head`. Do not enable `--splitting`: it emits relative `./chunk-HASH.js` imports, and Propshaft serves `chunk-HASH-<digest>.js`, so the relative import 404s in production.
- **foliate-js without PDF**: add `--external:./pdf.js` for the reader entry (`import("./pdf.js")` is never executed). Measured: 556 KB min / 175 KB gzip becomes 148 KB / 55 KB. foliate's `vendor/zip.js` and `vendor/fflate.js` are bundled normally. If the extra flag is not wanted in the shared script, `reader.js` can import `paginator.js`, `fixed-layout.js`, `epub.js`, `mobi.js`, `overlayer.js`, `epubcfi.js` and `progress.js` directly (27 KB min, plus zip.js) and skip `view.js`'s `makeBook`; #41 picks whichever is simpler.
- **PDF.js worker**: add the worker as a build entry so esbuild emits it as a plain file: `node_modules/pdfjs-dist/build/pdf.worker.min.mjs` (1.27 MB min / 380 KB gzip) which lands in `app/assets/builds/pdf.worker.min.js`. Propshaft digests it. The view passes its URL to the Stimulus controller (`data-pdf-reader-worker-url-value="<%= asset_path("pdf.worker.min.js") %>"`) and the controller sets `pdfjsLib.GlobalWorkerOptions.workerSrc` to it. Never resolve the worker with `import.meta.url`.
- **Directory-style assets** (`cmaps/` 1.6 MB, `standard_fonts/` 816 KB, `wasm/` 1.4 MB in `pdfjs-dist`) are fetched by directory prefix, which digested names break. Copy them at build time into `public/pdfjs/` (gitignored, a `build` script step `cp -R`), and pass `cMapUrl: "/pdfjs/cmaps/"`, `standardFontDataUrl: "/pdfjs/standard_fonts/"`, `wasmUrl: "/pdfjs/wasm/"`. They are fetched on demand (CJK or non-embedded fonts, JPEG2000/JBIG2 images), never on page load. `public/` is already served with 1-year caching in production (`config/environments/production.rb`). The Dockerfile `assets:precompile` step runs `yarn build`, so the copy happens during `docker build`.
- Sizes added to a reader page: reflowable about 55 KB gzip; PDF about 134 KB gzip core plus the worker (380 KB gzip) loaded in a Web Worker, not parsed on the main thread. Comics add no library at all.
- PDF.js options to set: `isEvalSupported: false` (keeps `unsafe-eval` out of the CSP) and `enableScripting: false` (PDF JavaScript is never run).

## 8. File delivery

- **PDF needs HTTP Range** so PDF.js can show page 1 of a 1,000-page file without downloading all of it (`getDocument({ url, rangeChunkSize: 262144 })` issues `Range` requests when the server answers `Accept-Ranges: bytes`). Without it PDF.js downloads the whole file first. It still works, only slower.
- **EPUB, MOBI, AZW3 do not need Range.** foliate-js `makeBook(url)` fetches the whole file as a `Blob` (zip.js then reads entries from the Blob, no further requests). That is fine for books (typically below 50 MB). It is the reason comics do not use this path.
- **Rails**: `send_file` in Rails 8.1 does not implement `Range` (verified: no range handling in `ActionController::DataStreaming`). In production, set `config.action_dispatch.x_sendfile_header = "X-Sendfile"` so `Rack::Sendfile` hands the file to Thruster, which implements X-Sendfile and serves ranges itself (Thruster README: "X-Sendfile support", `X_SENDFILE_ENABLED` defaults on). The books controller uses `send_file path, type:, disposition: :inline` after checking authorization; the path is built from the `Book` record, never from request parameters.
- **Development** has no Thruster: Range requests get a full 200 response and PDF.js falls back to a full download. Acceptable. Specs that exercise ranges belong in a Thruster-fronted environment, not in request specs.
- Comic pages are small images served directly with `send_data` / `send_file` and an `ETag` (checksum + index), no Range needed.

## 9. License compatibility with AGPL-3.0

| Component | License | Compatible with AGPL-3.0 |
|---|---|---|
| foliate-js | MIT | Yes |
| zip.js (vendored in foliate-js) | BSD-3-Clause | Yes |
| fflate (vendored in foliate-js) | MIT | Yes |
| pdfjs-dist | Apache-2.0 | Yes (Apache-2.0 is compatible with GPLv3 and AGPLv3 only, not GPLv2: fine for this project) |
| libarchive / `bsdtar` (`libarchive-tools`) | BSD-2-Clause | Yes |
| rubyzip | BSD-2-Clause | Yes |
| `unar` (rejected) | LGPL-2.1+ | Yes |
| `unrar` (rejected) | Non-free | No: cannot ship |
| epub.js (rejected) | BSD-2-Clause | Yes |
| Readium ts-toolkit (rejected) | BSD-3-Clause | Yes |

Nothing flagged for the chosen stack.

## 10. Decision and consequences

Chosen stack: see the table at the top. Rejected: epub.js (unmaintained), Readium ts-toolkit (no MOBI/AZW3, needs a manifest layer; kept as the fallback if foliate-js dies), foliate-js for PDF (experimental, `import.meta.url` assets break with bundling), foliate-js `comic-book.js` (downloads the whole archive), `unrar` (non-free), `unar` (redundant next to bsdtar).

Known limits:

- foliate-js is pinned to a commit and has no releases; upgrades are manual and need the reader specs.
- A foliate-js reader holds the whole book in memory as a Blob. Fine up to tens of MB.
- No PDF highlights, no PDF reflow, no comic highlights in V1.
- `position` is engine-specific and only shown, never compared.
- PDF in development has no Range support.
- CJK/non-embedded-font PDFs need the `public/pdfjs/` assets; if the copy step is missing they render with fallback fonts.

Impact on follow-up issues:

- **#41** (reflowable reader): `app/javascript/reader.js` entry on foliate-js, `reader:relocate` event carrying the locator of section 4.1, DRM and encrypted-content refusal at open (see edge cases), CSP block (section Security), hostile-EPUB system spec.
- **#42** (PDF): `pdfjs-dist` viewer, worker entry plus `public/pdfjs/` copy step, `x_sendfile_header`, locator 4.2.
- **#43** (comics): `GET /books/:book_id/pages/:index`, shared `Extractors::ComicArchive`, `storage/cache/comics/`, explicit `rubyzip` in the `Gemfile`, locator 4.3.
- **#44**: validation per sections 4 and 5. `percentage` from `totalProgression`.
- **#45**: font, theme, spread and direction are display settings and never part of the locator.
- **#46**: bookmarks reuse the locator of section 4, any format.
- **#47**: EPUB/MOBI/AZW3 only, sections 4.4 and 6.

## Edge cases

- **EPUB 2 vs 3**: foliate-js reads the EPUB 3 nav document and falls back to the EPUB 2 NCX (`navMap`/`navPoint`). Both give the same `section.id` hrefs, so locators do not depend on which TOC exists.
- **Fixed-layout EPUB**: detected from `rendition:layout` / the iBooks `fixed-layout` option and rendered by `fixed-layout.js` (pre-paginated spreads). The locator is the same (`href` + `cfi` + progression, where `progression` is 0 per spread).
- **DRM** (detected at import by the extractors, `Extractors::DrmProtected` from #21, not in the browser):
  - EPUB: `META-INF/rights.xml` or `META-INF/license.lcpl` present, or `META-INF/encryption.xml` listing any algorithm other than font obfuscation (`http://www.idpf.org/2008/embedding`, `http://ns.adobe.com/pdf/enc#RC`). foliate-js only logs "Unknown encryption algorithm" and would show garbage, so the reader must refuse before opening.
  - MOBI/AZW3: encryption field of the PalmDOC header (offset 12, 2 bytes) is not 0. foliate-js defines the field but never checks it.
  - PDF: `/Encrypt` dictionary that needs a password. PDF.js raises `PasswordException`.
  - Message (key `reader.errors.drm_protected`): "This book is protected by DRM and cannot be opened in SnugRead. Remove the protection with the tool you bought it from, then re-import it." Marked on the book at import so the reader link is disabled, and also shown if the reader opens such a book anyway.
- **Very large files**: PDF is streamed with Range and PDF.js renders only visible pages (keep at most 3-5 page canvases, cap canvas scale for memory). Comics are served one page at a time, so a 500 MB comic costs one image per request. Reflowable books are fetched as a Blob (fine for typical sizes; a book over 100 MB is not a V1 target).
- **Solid RAR**: whole-archive extraction once into `storage/cache/comics/<checksum>/` (section 3).
- **Locator saved before the file changed (new checksum)**: the CFI or `href` fails to resolve, fall back to `totalProgression` (section 4 resolution order). `progress` rows keep the locator; the next save overwrites it.
- **Right-to-left and vertical writing**: EPUB `page-progression-direction` is read into `book.dir` (used by `fixed-layout.js` for spread order) and the paginator detects `writing-mode: vertical-*` and `direction: rtl` from the section CSS, flipping page turns. `progression` always runs 0 to 1 in reading order, so it needs no direction handling. Comics RTL comes from `ComicInfo` `Manga` and is #43's display concern.

## Security

- **Book HTML**: foliate-js renders each section in an iframe with `sandbox="allow-same-origin allow-scripts"` (set in `paginator.js`; `allow-scripts` is needed for event handling because of WebKit bug 218086). That means **the sandbox alone does not stop a book's own scripts**, and `allow-same-origin` gives them the app origin. Mitigation is a strict Content Security Policy on the reader page: section documents are `blob:` URLs and inherit the CSP of the page that created them, so inline and external scripts inside a book are blocked. #41 must prove it with a system spec that opens an EPUB containing `<script>` and an `onerror` handler and asserts nothing runs and the app cookie is unreachable. If the spec fails on some browser, drop to a local patch of the pinned foliate-js (pinned SHA, so a patch is stable).
- **CSP for the reader pages** (scoped to the reader controllers with `content_security_policy do |policy| ... end`, as the app has no global policy yet):

  ```
  default-src 'self';
  script-src 'self' 'wasm-unsafe-eval';
  worker-src 'self';
  style-src 'self' 'unsafe-inline' blob:;
  img-src 'self' blob: data:;
  font-src 'self' blob: data:;
  media-src 'self' blob:;
  connect-src 'self' blob:;
  frame-src blob:;
  object-src 'none';
  base-uri 'none';
  form-action 'self';
  frame-ancestors 'self'
  ```

  Notes: no `unsafe-eval` (PDF.js `isEvalSupported: false`); `unsafe-inline` for styles is required because foliate-js and books inject `<style>`, and `blob:` because the style sheets of a book are loaded from such addresses (what they can fetch stays limited by `img-src` and `font-src`); `frame-ancestors` is `'self'` and not `'none'` because the frames of a book inherit the policy and WebKit applies it to them: with `'none'` no reflowable book opens in Safari; `wasm-unsafe-eval` is for the PDF.js image decoders only and can be dropped on the EPUB-only page; `script-src` deliberately has no `blob:`, which is what blocks scripts inside book iframes.
- **Archive extraction**: see section 2. `bsdtar` refuses path traversal by default and is never called with `-P`; extraction targets only the per-book cache directory; entries are addressed by page index from the precomputed list; `rubyzip` 3 rejects entries that resolve outside the destination, and CBZ pages are streamed from memory, not extracted.
- **Book bytes** are authorized through the `Book` record and served from a path built server-side. No request parameter ever contributes to a file path.
