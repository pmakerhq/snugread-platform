---
name: SnugRead
description: Hearth by night. A lamp-lit reading room by day, a night-green reading van after dark.
colors:
  paper: "#F5F2ED"
  surface: "#FDFCFA"
  sunk: "#ECE7E0"
  raised: "#FFFEFC"
  ink: "#241C17"
  ink-muted: "#6B5F56"
  ink-subtle: "#8E847C"
  line-strong: "#8E847C"
  tomato: "#C2331A"
  tomato-deep: "#9E2712"
  tomato-blush: "#F9DED6"
  tomato-ink: "#8F2412"
  success: "#2E6B3F"
  warning: "#7A4F00"
  danger: "#A4262C"
  info: "#2B5B84"
  shelf-oak: "#A07F5E"
  night-paper: "#0E1C18"
  night-surface: "#142621"
  night-sunk: "#10201C"
  night-raised: "#1D3530"
  night-ink: "#EEF3EA"
  night-ink-muted: "#A9BDB4"
  ember: "#FF7A5C"
  ember-light: "#FF9A82"
  sepia-paper: "#EFE2C6"
  sepia-ink: "#3B2A1A"
  sepia-rust: "#A8341A"
typography:
  display:
    fontFamily: "Young Serif, Georgia, serif"
    fontSize: "3.5rem"
    fontWeight: 400
    lineHeight: 1.07
  headline:
    fontFamily: "Young Serif, Georgia, serif"
    fontSize: "2.75rem"
    fontWeight: 400
    lineHeight: 1.14
    letterSpacing: "-0.01em"
  title:
    fontFamily: "Young Serif, Georgia, serif"
    fontSize: "1.625rem"
    fontWeight: 400
    lineHeight: 1.23
  body:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "1rem"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 600
    lineHeight: 1.43
  reading:
    fontFamily: "Newsreader, Georgia, serif"
    fontSize: "1.25rem"
    fontWeight: 400
    lineHeight: 1.6
  mono:
    fontFamily: "Atkinson Hyperlegible Mono, ui-monospace, monospace"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.43
rounded:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "24px"
  2xl: "28px"
  full: "9999px"
spacing:
  "1": "4px"
  "2": "8px"
  "3": "12px"
  "4": "16px"
  "5": "20px"
  "6": "24px"
  "8": "32px"
  "10": "40px"
  "12": "48px"
  "16": "64px"
  "24": "96px"
components:
  button-primary:
    backgroundColor: "{colors.tomato}"
    textColor: "{colors.surface}"
    rounded: "{rounded.full}"
    padding: "0 20px"
    height: "44px"
    typography: "{typography.label}"
  button-primary-hover:
    backgroundColor: "{colors.tomato-deep}"
  button-secondary:
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    padding: "0 20px"
    height: "44px"
  button-quiet:
    backgroundColor: "{colors.sunk}"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    padding: "0 20px"
    height: "44px"
  input:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "0 14px"
    height: "44px"
  pill-reading:
    backgroundColor: "{colors.tomato-blush}"
    textColor: "{colors.tomato-ink}"
    rounded: "{rounded.full}"
    padding: "6px 12px"
  nav-item-active:
    backgroundColor: "{colors.raised}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "0 12px"
    height: "44px"
  book-cover:
    rounded: "4px 12px 12px 4px"
    width: "140px"
    height: "210px"
---

# Design System: SnugRead

The normative token source is `design/tokens.json` (mirrored from the SnugRead Design System artifact); `bin/rails design:tokens` generates `app/assets/stylesheets/snugread/tokens.css`. Component classes live in `app/assets/stylesheets/snugread/components.css`. Per-component cards: `docs/design-system/components/`. This file is the summary agents read first.

## Overview

**Creative North Star: "Hearth by night"**

SnugRead should feel like curling up with a good book. In daylight it is a lamp-lit reading room: warm grey paper, ink-brown type, one tomato accent. After dark it becomes a night-green reading van with the lamps on: deep green surfaces, mint-white type, an ember accent. A sepia theme exists for the reader. The same type, shapes and details carry through all three, so switching theme never feels like switching apps.

The chrome stays quiet so the books carry the color. Covers are drawn like real books, square at the spine with a stitched texture and rounded at the fore-edge; they open a few degrees on hover and stand on a wooden shelf plank in cover rows. Playfulness lives in these small, physical details, never in confetti, bounce, mascots or emoji. Readability comes first: a hyperlegible interface face, generous line height, 44px targets, WCAG 2.2 AA in every theme.

Rejected on purpose: purple gradients, glassmorphism, glows, hard offset shadows, uppercase tracked labels, eyebrow labels, pulsing badges, emoji icons, status shown by color alone.

**Key Characteristics:**
- Warm grey and tomato by day, night green and ember after dark, sepia for reading.
- A soft bookish serif (Young Serif) for titles only; Atkinson Hyperlegible Next for everything else.
- Pill buttons, 12px fields, 24px panels, covers with a square spine and round fore-edge.
- Soft, warm, downward shadows in light; hairline rings plus shadows in dark.
- Every status is an icon plus a word.

## Colors

A quiet warm-neutral ground with one bold accent per theme; status colors are toned to sit inside the palette.

### Primary
- **Tomato** (light accent): primary buttons, progress fills, links, the current nav icon, focus ring. 5:1 on paper; text on it is surface.
- **Tomato Deep**: hover and pressed state of tomato fills and links.
- **Tomato Blush** with **Tomato Ink**: highlighted surfaces (continue-reading card, selected row, active chip) and the accent-colored text placed on them.
- **Ember** (dark accent): the night counterpart of tomato on night green, 6:1 on night surface; text on ember is night sunk green, never white.
- **Sepia Rust**: the accent inside the sepia reader theme.

### Neutral
- **Warm Paper / Surface / Sunk / Raised**: page ground, panels and inputs, sidebar and wells, active nav item and hovered row.
- **Ink Brown / Ink Muted / Ink Subtle**: primary text (15:1), metadata and placeholders (5.5:1), disabled text only.
- **Night Paper / Night Surface / Night Sunk / Night Raised** with **Night Ink** and **Night Ink Muted**: the same roles after dark.
- **Shelf Oak**: the plank under cover rows. Decorative only.

### Named Rules
**The Books Carry the Color Rule.** Covers, the shelf plank and one accent are the only saturated things on a screen. Surfaces, borders and text stay neutral.

**The One Tomato Rule.** One filled accent button per view. A second action becomes secondary (ink outline) or quiet (sunk fill).

**The Icon Plus Word Rule.** Finished, reading, duplicate, error, read-only: always an icon and a word, never a colored dot or a tint alone.

## Typography

**Display Font:** Young Serif (with Georgia, serif)
**Body Font:** Atkinson Hyperlegible Next (with system-ui, sans-serif)
**Reading Font:** Newsreader (with Georgia, serif); OpenDyslexic as a reader option
**Mono Font:** Atkinson Hyperlegible Mono, for file paths, checksums and tokens

**Character:** a plump, friendly bookish serif for names of things, paired with a face designed for low-vision readers for everything you have to read quickly.

### Hierarchy
- **Display** (400, 56/60): hero titles on first-run setup, sign-in and empty states.
- **Headline** (400, 44/50): page titles.
- **Title** (400, 26/32; 32/38 for a book title, 20/26 for card titles): section, card and modal titles.
- **Body** (400, 16/24; 18/28 lead): all running interface text, capped at 70ch. 600 for emphasis.
- **Label** (600, 14/20): form labels, table headers, pill text. Sentence case, no tracking.
- **Caption** (400, 13/18): timestamps and cover captions; the minimum size.
- **Reading** (400, 20/32 default, 18/30 and 22/36 options): book text in the reader, 65ch measure.

### Named Rules
**The Two Weights Rule.** 400 and 600 only. Young Serif is never bolded and never used below 20px.

**The Sentence Case Rule.** No uppercase labels, no letter-spaced captions, no italic emphasis in the interface.

## Layout

A 4px spacing grid (4, 8, 12, 16, 20, 24, 32, 40, 48, 64, 96). Space inside a group is smaller than between groups: 8 inside controls, 16 between fields, 32 between sections, 48 between page bands. Desktop uses an app shell (radius 28) with a 248px sunk sidebar and a fluid content column padded 40px; cover grids use `repeat(auto-fill, minmax(140px, 1fr))` with 28px gaps. Below 768px the sidebar becomes a five-item bottom bar (Home, Library, Search, Lists, You), grids drop to two or three columns, filter rows stack, and modals become bottom sheets. The reader hides all chrome by default and keeps text at a 65ch measure.

## Elevation & Depth

Depth is soft and warm in light and ringed in dark. Light shadows are brown-tinted and offset downward; dark shadows add a 1px mint hairline ring because shadow alone vanishes on green. Book covers are the only elements with a strong shadow.

### Shadow Vocabulary
- **Small** (`0 1px 2px rgba(36,28,23,.06)`): active nav item, toggle knob, chips.
- **Medium** (`0 1px 2px rgba(36,28,23,.05), 0 8px 24px rgba(36,28,23,.07)`): cards, menus, toasts.
- **Large** (`0 2px 4px rgba(36,28,23,.06), 0 24px 48px rgba(36,28,23,.12)`): app shell, modals, reader settings panel.
- **Cover** (`0 8px 18px rgba(36,28,23,.20)`): book covers only.

### Named Rules
**The No Glow Rule.** No colored shadows, no halos, no hard zero-blur offsets, no backdrop blur.

## Shapes

Friendly rounded forms with one bookish exception. Buttons, pills, toggles and progress bars are full pills; inputs, nav items, rows and menus use 12px; small cards and toasts 16px; panels and modals 24px; the app shell 28px. Book covers are square at the spine (4px) and round at the fore-edge (12px), with a 12px stitched spine texture on the left. Checkboxes use 6px corners.

## Components

Tactile and quietly confident: things press down slightly (scale .97) and lift a little on hover; nothing bounces.

### Buttons
- **Shape:** full pill, 44px tall, 20px side padding, 16px label at 600.
- **Primary:** tomato fill, surface text; ember fill with night-sunk text in dark.
- **Hover / Focus:** tomato deep fill; 3px focus outline in the accent with 3px offset; press scales to .97.
- **Secondary / Quiet / Ghost / Danger:** ink outline; sunk fill; transparent; danger fill. Disabled is sunk fill with subtle text. Loading shows an inline spinner and `aria-busy`.

### Chips (status pills)
- **Style:** full pill, 14px label at 600, 16px icon, soft status background with its status text (finished, reading, duplicate, can't open, info).
- **State:** filter chips use tomato blush and tomato ink when active.

### Cards / Containers
- **Corner Style:** 16px small cards, 24px panels.
- **Background:** surface on paper; tomato blush for the continue-reading card.
- **Shadow Strategy:** medium; large for the app shell and modals.
- **Internal Padding:** 20 to 28px.

### Inputs / Fields
- **Style:** 2px line-strong border, surface fill, 12px radius, 44px tall, label above, help below.
- **Focus:** border and 3px outline in the accent.
- **Error / Disabled:** danger border on danger-soft fill with an icon and message below; sunk fill with subtle text.

### Navigation
- **Sidebar:** sunk background, Young Serif wordmark with the accent on "Read", 44px items with 20px icons; current item on raised with a small shadow, semibold, accent icon.
- **Bottom bar (mobile):** surface, five items with icon and label; the current item gets ink text, an accent icon and a short accent bar above.

### Book Cover Card (signature)
Square spine, round fore-edge, stitched spine texture, cover shadow; format chip at the bottom left, optional progress strip along the bottom edge; title, author and status (icon plus word) below. Opens 14 degrees on hover. Books without art get a generated cover: one of six cover colors with the title in Young Serif.

### Shelf (signature)
Cover rows stand on a 14px oak plank with a highlight on top and a soft shadow below. Used for "Recently added", series rows and the home page.

## Do's and Don'ts

### Do:
- **Do** use role tokens (`bg-surface`, `text-ink-muted`, `border-line-strong`), never raw hex in views.
- **Do** keep one filled accent button per view and put the accent on the single thing that matters.
- **Do** pair every status with an icon and a word, and keep all targets at 44px or more.
- **Do** render the theme server side on `<html data-theme>` and test every screen in light, dark and sepia.
- **Do** honor `prefers-reduced-motion`: covers stop opening, page turns become instant, durations go to 0.

### Don't:
- **Don't** use purple gradients, glassmorphism, glows or hard offset shadows.
- **Don't** use uppercase tracked labels, eyebrow labels above headings, or pulsing badges.
- **Don't** use emoji as icons; use Lucide at 2px stroke.
- **Don't** bold Young Serif or set it below 20px; don't set running text below 16px.
- **Don't** put white text on ember; dark-theme accent fills take night-sunk text.
