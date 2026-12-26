# CLAUDE.md

Behavioral guidelines to reduce common LLM coding mistakes. Merge with project-specific instructions as needed.

**Tradeoff:** These guidelines bias toward caution over speed. For trivial tasks, use judgment.

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:
- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:
- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.

---

**These guidelines are working if:** fewer unnecessary changes in diffs, fewer rewrites due to overcomplication, and clarifying questions come before implementation rather than after mistakes.

---

# SnugRead — self-hosted e-book reading platform

## Context
Personal, self-hosted e-book library with a web reader and mobile apps.
Goal: a very simple and clean platform. Simplicity comes first: start with a platform
that works correctly. The whole library must be available and synced at once on every
device, reading progress included.

Domain: snugread.com.

Maintainer: senior Rails / Swift / Kotlin / DevOps engineer. No need to explain the
basics; favor Rails conventions and simplicity.

## Language
- Everything in the repository is in English: code, comments, documentation,
  CLAUDE.md, commit messages, PR descriptions, issues, UI copy defaults.
- The maintainer may talk to Claude in French; that never changes the language of
  anything written to the repository.

## Stack (decided)
- Ruby on Rails 8, Tailwind CSS, esbuild (jsbundling-rails), Hotwire (Turbo + Stimulus)
- SQLite in production + Solid Queue / Solid Cache / Solid Cable (no Postgres, no Redis)
- Authentication: built-in Rails 8 generator + API tokens
- Storage, two separate stores with different rules:
  - Books: plain files on disk in library folders (managed under `storage/library/`,
    or external mounted folders). Precious: never modified without backing up the
    original first; external folders read-only by default; readable layout usable by
    other tools. Never stored through Active Storage.
  - Images (covers, thumbnails): Active Storage service `images` (`storage/images/`,
    `SNUGREAD_IMAGES_PATH`). Disposable: regenerable from the books, excluded from
    backups, safe to purge. Other disposable caches (e.g. extracted comic pages) live
    in `storage/cache/` with the same rules.

## Self-hosted distribution
Community project: ship a Docker image anyone can deploy on their own instance.
- Multi-stage Docker image, assets compiled during `docker build`, never committed.
- On container start, the database is prepared and migrations run automatically
  (`bin/docker-entrypoint` → `bin/rails db:prepare`).
- All configuration goes through environment variables.
- No manual step to start: `docker compose up` must be enough.
- Multi-arch image (amd64 + arm64), built and published to GHCR by GitHub Actions.
- Docker `HEALTHCHECK` on `/up` (native Rails endpoint).
- A single persistent volume: `/rails/storage` (SQLite databases + Active Storage files).

## Conventions
- Always follow Ruby on Rails guidelines and conventions (the Rails Way).
- For every feature, first search for an existing library that does the job (Ruby gem,
  npm package, Stimulus component, system tool) and use it. Do not rewrite what
  already exists. Examples of gems that bring structure and simplicity:
  `view_component`, `strong_migrations`.
- Only well-maintained libraries: a release or commit in the last 12 months, not
  archived, issues answered, compatible with Ruby 4 / Rails 8 (or current Node for
  npm), license compatible with AGPL-3.0, reasonable adoption. When two libraries fit,
  pick the better maintained one. If none qualifies, write the minimum code ourselves
  and say why in the pull request.
- Front-end: Turbo (Drive, Frames, Streams) + Stimulus as much as possible, no JS
  framework. Reuse existing Stimulus controllers (e.g. `tailwindcss-stimulus-components`,
  `stimulus-components`) before writing one.
- Interactivity: make the UI feel alive with Stimulus (existing stimulus-components
  first): instant feedback, inline editing, optimistic updates, smooth transitions,
  keyboard shortcuts. Always progressive enhancement (works without JS where
  possible) and respect `prefers-reduced-motion`.
- UI validation: every feature with UI is checked in a real browser before its pull
  request: RSpec system specs driven by Playwright (`capybara-playwright-driver`) for
  the main flows, plus a manual UI/UX pass (Playwright or Claude in Chrome) covering
  desktop and mobile widths, keyboard navigation, light/dark themes and empty/error
  states. Attach screenshots to the pull request.
- Tests: RSpec (`rspec-rails`), not Minitest. Start with simple tests (models,
  requests) and grow them along with the project.
- Adding a dependency: state in the pull request which library was chosen, the
  alternatives considered and the maintenance evidence (last release, activity).
- Naming: identifiers, paths, images and services use `snugread`; only the
  user-facing app name is `SnugRead`. Never `snug_read`.

## Selected gems and tools
- Tests: `rspec-rails`, `factory_bot_rails`, `shoulda-matchers`, `rubocop-rspec`,
  `rswag` (API specs → OpenAPI docs).
- Database: `strong_migrations`, `annotaterb`. Full-text search via native SQLite FTS5.
- Uploads: type and size validated before a file enters a library; covers stored with
  Active Storage + `active_storage_validations`, `image_processing` for variants;
  file checksum (SHA-256) to detect duplicates.
- Pagination: `pagy`.
- Jobs: Solid Queue, monitored from the admin Activity page.
- Front: `view_component`; `wicked` for multi-step wizards (onboarding).
- Icons: Heroicons only, through the `heroicon` gem (check it ships Heroicons v2 and
  supports Rails 8; otherwise use the maintained `heroicons` gem). No other icon set,
  no inline ad-hoc SVGs, no emoji as icons.
- Self-hosted: `litestream` (continuous SQLite backups).
- Quality: `i18n-tasks`.

## Import and metadata
- Solid Queue job on import: extract title / author / cover
- EPUB: epub-parser gem; PDF: pdf-reader gem; previews via Poppler
- Incremental sync: clients only fetch what changed (stable identifiers + updated_at)

## Design system (mandatory for every UI change)
Direction "Hearth by night": warm grey + tomato in light, night green + ember in dark, sepia reader theme.
Every view, ViewComponent and Stimulus controller follows it; never invent colors, type, spacing,
radii, shadows or components outside it.
- Read first: `docs/design-system/README.md` (brand book, a11y contract, copy rules), then the card of
  each component you touch in `docs/design-system/components/<Comp>.md`, then the screen mockup in
  `docs/design-system/screens.md` for the page you build.
- Tokens: `design/tokens.json` is the source; `bin/rails design:tokens` regenerates
  `app/assets/stylesheets/snugread/tokens.css` (CSS variables per theme + Tailwind v4 `@theme`). Never
  edit tokens.css by hand; use role utilities (`bg-surface`, `text-ink-muted`, `border-line-strong`).
- Components: `app/assets/stylesheets/snugread/components.css` holds the `.sr-*` classes. ViewComponents
  live in `app/components/sr/` (`Sr::ButtonComponent`...) and render those classes; layout around them
  uses Tailwind utilities. State comes from native attributes (`disabled`, `aria-*`, `[open]`), not
  classes toggled by JavaScript.
- A new component or variant is added to the design system first (Claude Design artifact, then
  `docs/design-system/`), then built.
- Accessibility is non-negotiable: WCAG 2.2 AA in light, dark and sepia, 44px targets, visible focus,
  keyboard paths, `prefers-reduced-motion`, never color alone (icon + word).
- Visual references (Claude Design): design system
  https://claude.ai/artifact/Q66Ba73cau5Cos3enB6oYK and screens canvas
  https://claude.ai/artifact/6UuHdQfXpgV8ASa97PcFr4.

## Product scope
The V1 product specification is `docs/v1.md`, extended by `docs/v2.md`, which wins where they disagree. Build
only what they describe.
Implementation order: pinned issue #51 (V1 roadmap), wave by wave. Every feature has a
detailed GitHub issue in the `v1` milestone: read it before implementing, one branch
and one pull request per issue.

## Out of scope (for now)
- Everything listed as out of scope in `docs/v2.md` (OPDS, Kobo device sync, send by
  email…). Do not build or propose anything about them.
- No proposals for future phases: stick to the V1 and V2 specifications.

## API
- REST JSON: server identifier, limits and features, book list (pagination, filter by update date), download, conversion for native clients (CBR to CBZ, MOBI and AZW3
  to EPUB: `docs/decisions/0003-readable-files.md`), cover, progress,
  bookmarks, highlights, read status, collections, reading lists, series, authors, smart shelves, search in the books, closest books, library map, book filters,
  saved filters, reading statistics, upload and book management, library care, libraries, reader settings, comic settings, KOReader sync, dictionaries, account, API tokens, demo session,
  duplicated pages of comics, history and verified state of a book,
  administration (`/api/v1/admin`). Admin actions answer members with 403.
- Progress stored in Readium Locator format.
- Best practices:
  - Versioned namespace: `Api::V1`, routes `/api/v1/...`, dedicated controllers
    inheriting from an `Api::V1::BaseController` (`ActionController::API`, no session
    or CSRF).
  - Token authentication: `Authorization: Bearer <token>` header
    (`authenticate_with_http_token`), tokens stored hashed, revocable.
  - Serialization: `jbuilder`.
  - `pagy` pagination, metadata in headers or body, always consistent.
  - Incremental sync: `updated_since` parameter, stable ordering, native HTTP caching
    (`fresh_when` / `stale?`, ETag).
  - Single JSON error format, correct HTTP status codes (401, 403, 404, 422, 429).
  - Native Rails 8 rate limiting (`rate_limit`).
  - CORS via `rack-cors`, only if a client from another origin needs it.
  - Every endpoint covered by an `rswag` spec; the OpenAPI docs are generated, never
    written by hand.

## Initial models
Library (folder, managed or external, writable flag), Book (file path in a library,
checksum, metadata, format), ReadingProgress (user, book,
locator JSON, device, updated_at), Device / ApiToken.

## Public repository rules
- Never commit master.key, .env, Rails credentials or any secret; configuration comes
  from environment variables only.
- No books in the repository; test fixtures use public-domain EPUBs only.
- `app/assets/builds/` in .gitignore.
- GitHub Actions CI: RSpec, Brakeman, RuboCop.
- README with a `docker compose up` that works on the first try.
- License: AGPL-3.0 (hosted forks stay open).

## Priorities
1. Libraries, import and file analysis (metadata extraction)
2. Web reader + progress sync
3. Organization, search and the rest of `docs/v1.md`
