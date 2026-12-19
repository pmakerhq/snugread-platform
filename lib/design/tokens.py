"""Single source for SnugRead tokens. Writes:
 - DS tokens.json
 - repo app/assets/stylesheets/snugread/tokens.css (raw vars + Tailwind v4 @theme inline)
 - scratch sr-tokens.css (raw vars only, for canvas artboards)
"""
import json, sys, pathlib
OUT_DS, OUT_REPO, OUT_RAW = sys.argv[1:4]

themes = ["light", "dark", "sepia"]
C = [  # name, light, dark, sepia, usage
 ("paper", "#F5F2ED", "#0E1C18", "#EFE2C6", "Page background behind the app shell; reader page in that theme."),
 ("surface", "#FDFCFA", "#142621", "#F6EBD3", "Main panels, cards, inputs, menus, modals."),
 ("sunk", "#ECE7E0", "#10201C", "#E5D5B4", "Sidebar, table headers, wells, disabled fills."),
 ("raised", "#FFFEFC", "#1D3530", "#FAF1DE", "Active nav item, hovered row, popovers above surface."),
 ("ink", "#241C17", "#EEF3EA", "#3B2A1A", "Primary text and icons. 13:1 or more on every surface."),
 ("ink-muted", "#6B5F56", "#A9BDB4", "#6A5237", "Secondary text, metadata, placeholders. 4.5:1 or more on paper, surface and sunk."),
 ("ink-subtle", "#8E847C", "#7E918A", "#9A8466", "Disabled text only. Never for information a reader needs."),
 ("line", "rgba(36,28,23,0.12)", "rgba(238,243,234,0.10)", "rgba(59,42,26,0.16)", "Hairlines between groups, card outlines in dark."),
 ("line-strong", "#8E847C", "#6F857C", "#8C7556", "Control borders (inputs, checkboxes, outline buttons). 3:1 or more against surface."),
 ("accent", "#C2331A", "#FF7A5C", "#A8341A", "Tomato by day, ember by night. Primary buttons, progress fills, links, selected state. One accent per screen region."),
 ("accent-hover", "#9E2712", "#FF9A82", "#8A2A14", "Hover and pressed state of accent fills and links."),
 ("on-accent", "#FDFCFA", "#10201C", "#FDF8EE", "Text and icons on accent fills. 5:1 or more."),
 ("accent-soft", "#F9DED6", "#23403A", "#F3D3BE", "Highlighted surface: continue-reading card, selected row, active filter chip."),
 ("accent-ink", "#8F2412", "#FF8F75", "#8A2A14", "Accent-coloured text on accent-soft (Reading status, chip labels). 4.5:1 or more."),
 ("focus", "#C2331A", "#FF7A5C", "#A8341A", "Focus ring: 3px outline, 3px offset. 3:1 or more against paper and surface."),
 ("success", "#2E6B3F", "#7FD6A0", "#2E5E33", "Finished, saved, import done. Always with an icon and a word."),
 ("success-soft", "#E4EEE2", "#1D3530", "#DDE3C6", "Background of success pills and banners."),
 ("warning", "#7A4F00", "#FFC93C", "#6E4700", "Duplicates, metadata to review, read-only notices. Always with an icon and a word."),
 ("warning-soft", "#F5E8C8", "#1D3530", "#EEDAA8", "Background of warning pills and banners."),
 ("danger", "#A4262C", "#FFA3A3", "#962226", "Errors, problem files, destructive actions. Always with an icon and a word."),
 ("danger-soft", "#F6DADB", "#1D3530", "#F1CFC6", "Background of danger pills, banners and field errors."),
 ("info", "#2B5B84", "#8EC5FF", "#2B5277", "Neutral notices: scanning, syncing, tips."),
 ("info-soft", "#DCE7F2", "#1D3530", "#DCE2DD", "Background of info pills and banners."),
 ("shelf", "#A07F5E", "#5B4330", "#8F6E4E", "The wooden shelf plank under cover rows. Decorative only."),
 ("scrim", "rgba(36,28,23,0.48)", "rgba(5,12,10,0.64)", "rgba(59,42,26,0.48)", "Backdrop behind modals and the mobile drawer."),
 ("cover-1", "#8C3B2E", "#8C3B2E", "#8C3B2E", "Generated cover fallback when a book has no cover image."),
 ("cover-2", "#27406B", "#27406B", "#27406B", "Generated cover fallback."),
 ("cover-3", "#3D4A2A", "#3D4A2A", "#3D4A2A", "Generated cover fallback."),
 ("cover-4", "#2D6E73", "#2D6E73", "#2D6E73", "Generated cover fallback."),
 ("cover-5", "#A86A12", "#A86A12", "#A86A12", "Generated cover fallback."),
 ("cover-6", "#5A3B2E", "#5A3B2E", "#5A3B2E", "Generated cover fallback."),
 ("cover-ink", "#F5F2ED", "#F5F2ED", "#F5F2ED", "Title text on generated covers. 4.5:1 or more on every cover-N."),
]
SHADOW = [
 ("elevation-sm", "0 1px 2px rgba(36,28,23,0.06)", "0 1px 2px rgba(0,0,0,0.30)", "0 1px 2px rgba(59,42,26,0.08)", "Active nav item, chips, toggles knob."),
 ("elevation-md", "0 1px 2px rgba(36,28,23,0.05), 0 8px 24px rgba(36,28,23,0.07)", "0 0 0 1px rgba(238,243,234,0.08), 0 8px 24px rgba(0,0,0,0.30)", "0 1px 2px rgba(59,42,26,0.06), 0 8px 24px rgba(59,42,26,0.10)", "Cards, dropdown menus, toasts."),
 ("elevation-lg", "0 2px 4px rgba(36,28,23,0.06), 0 24px 48px rgba(36,28,23,0.12)", "0 0 0 1px rgba(238,243,234,0.08), 0 24px 48px rgba(0,0,0,0.45)", "0 2px 4px rgba(59,42,26,0.08), 0 24px 48px rgba(59,42,26,0.16)", "App shell, modals, reader settings panel."),
 ("elevation-cover", "0 8px 18px rgba(36,28,23,0.20)", "0 8px 18px rgba(0,0,0,0.40)", "0 8px 18px rgba(59,42,26,0.24)", "Book covers. Never on anything else."),
]
SPACE = [(1,4,"Icon to label in tight pills."),(2,8,"Icon to label, gaps inside controls."),(3,12,"Gap between chips, list row inner gap."),(4,16,"Compact panel padding, form field gap."),(5,20,"Card padding (small)."),(6,24,"Card padding, grid gap of cover rows."),(8,32,"Gap between sections inside a page."),(10,40,"Main content padding."),(12,48,"Gap between page bands."),(16,64,"Page edge on wide screens."),(24,96,"Empty state breathing room.")]
RADIUS = [("radius-xs","4px","Cover spine side, format chips on covers."),("radius-sm","8px","Checkboxes, small tags, tooltips."),("radius-md","12px","Inputs, selects, nav items, menu items, list rows, cover open side."),("radius-lg","16px","Small cards, dropzone, toasts."),("radius-xl","24px","Panels, modals, continue-reading card."),("radius-2xl","28px","The app shell."),("radius-full","9999px","Buttons, pills, toggles, avatars, progress bars.")]
DURATION = [("duration-fast","120ms","Hover, press, toggle knob."),("duration-base","200ms","Menus, tooltips, tabs."),("duration-slow","320ms","Modals, drawers, cover lift."),("duration-page","480ms","Reader page turn.")]
EASING = [("ease-out-soft","cubic-bezier(0.2, 0.8, 0.2, 1)","Default for everything that enters or responds."),("ease-in-out-page","cubic-bezier(0.4, 0, 0.2, 1)","Reader page turn and slide transitions.")]
Z = [("z-raised","10","Hovered cover, sticky table header."),("z-sticky","20","Sticky top bar, mobile bottom bar."),("z-dropdown","30","Menus, suggestions, select lists."),("z-overlay","40","Scrim, drawer."),("z-modal","50","Modals, reader settings panel on mobile."),("z-toast","60","Toasts."),("z-tooltip","70","Tooltips.")]

FAM = {
 "display": "\"Young Serif\", Georgia, serif",
 "sans": "\"Atkinson Hyperlegible Next\", system-ui, sans-serif",
 "reading": "\"Newsreader\", Georgia, serif",
 "dyslexic": "\"OpenDyslexic\", \"Atkinson Hyperlegible Next\", sans-serif",
 "mono": "\"Atkinson Hyperlegible Mono\", ui-monospace, monospace",
}
TYPE = [
 ("Display", "display", [
  ("display-xl","56px","60px",400,"Hero titles: first-run setup, sign-in, empty states."),
  ("display-lg","44px","50px",400,"Page titles (h1)."),
  ("display-md","32px","38px",400,"Book title on the book page, section heroes."),
  ("display-sm","26px","32px",400,"Section titles (h2)."),
  ("display-xs","20px","26px",400,"Card titles, modal titles (h3)."),
 ]),
 ("Interface", "sans", [
  ("body-lg","18px","28px",400,"Lead paragraphs, descriptions on the book page."),
  ("body","16px","24px",400,"Default text. Never smaller for running text."),
  ("body-strong","16px","24px",600,"Emphasis inside body, list row titles."),
  ("label","14px","20px",600,"Form labels, table headers, pill text."),
  ("body-sm","14px","20px",400,"Metadata, helper text."),
  ("caption","13px","18px",400,"Cover captions, timestamps. Minimum size."),
  ("button","16px","16px",600,"Buttons and tabs."),
 ]),
 ("Reading", "reading", [
  ("reading-sm","18px","30px",400,"Reader body, small setting."),
  ("reading-md","20px","32px",400,"Reader body, default setting."),
  ("reading-lg","22px","36px",400,"Reader body, large setting."),
 ]),
 ("Code", "mono", [
  ("mono-sm","14px","20px",400,"File paths, checksums, API tokens."),
 ]),
]

tokens = {"name": "SnugRead", "version": 1,
 "color": {"themes": [{"id":"light","name":"Light"},{"id":"dark","name":"Dark (night green)"},{"id":"sepia","name":"Sepia"}],
   "tokens": [{"name": n, "value": {"light": l, "dark": d, "sepia": s}, "usage": u} for n,l,d,s,u in C]},
 "type": {"fonts": [], "families": FAM,
   "groups": [{"name": g, "family": f, "styles": [{"name": n, "fontSize": fs, "lineHeight": lh, "fontWeight": w, "usage": u} for n,fs,lh,w,u in st]} for g,f,st in TYPE]},
 "spacing": {"note": "4px grid. Tailwind v4 keeps --spacing: 0.25rem, so p-4 = space-4 = 16px.", "tokens": [{"name": f"space-{k}", "value": f"{v}px", "usage": u} for k,v,u in SPACE]},
 "radius": {"tokens": [{"name": n, "value": v, "usage": u} for n,v,u in RADIUS]},
 "shadow": {"tokens": [{"name": n, "value": {"light": l, "dark": d, "sepia": s}, "usage": u} for n,l,d,s,u in SHADOW]},
 "duration": {"note": "Under prefers-reduced-motion every duration becomes 0ms except opacity fades (120ms).", "tokens": [{"name": n, "value": v, "usage": u} for n,v,u in DURATION]},
 "easing": {"tokens": [{"name": n, "value": v, "usage": u} for n,v,u in EASING]},
 "zIndex": {"tokens": [{"name": n, "value": v, "usage": u} for n,v,u in Z]},
}
pathlib.Path(OUT_DS).write_text(json.dumps(tokens, indent=1, ensure_ascii=False) + "\n")

def block(sel, idx):
    lines = [f"  --{n}: {row[idx]};" for row in C for n in [row[0]]]
    lines += [f"  --{row[0]}: {row[idx]};" for row in SHADOW]
    return sel + " {\n" + "\n".join(lines) + "\n}\n"

raw = "/* SnugRead design tokens. Generated by tokens.py from the design system; do not edit by hand. */\n"
raw += block(":root,\n[data-theme=\"light\"]", 1)
raw += block("[data-theme=\"dark\"]", 2)
raw += "@media (prefers-color-scheme: dark) {\n" + block(":root:not([data-theme])", 2).replace("\n", "\n  ").rstrip() + "\n}\n"
raw += block("[data-theme=\"sepia\"]", 3)
stat = [f"  --font-{k}: {v};" for k,v in FAM.items()]
stat += [f"  --space-{k}: {v}px;" for k,v,_ in SPACE]
stat += [f"  --{n}: {v};" for n,v,_ in RADIUS + DURATION + EASING + Z]
raw += ":root {\n" + "\n".join(stat) + "\n  color-scheme: light dark;\n}\n"
raw += "@media (prefers-reduced-motion: reduce) {\n  :root {\n" + "\n".join(f"    --{n}: 0ms;" for n,_,_ in DURATION) + "\n  }\n}\n"
pathlib.Path(OUT_RAW).write_text(raw)

theme = ["@theme inline {"]
theme += [f"  --color-{row[0]}: var(--{row[0]});" for row in C]
theme += [f"  --font-{k}: {v};" for k,v in FAM.items()]
for g,f,st in TYPE:
    for n,fs,lh,w,u in st:
        rem = int(fs[:-2])/16; lhr = int(lh[:-2])/int(fs[:-2])
        theme += [f"  --text-{n}: {rem:g}rem;", f"  --text-{n}--line-height: {lhr:.4g};", f"  --text-{n}--font-weight: {w};"]
theme += [f"  --{n}: {v};" for n,v,_ in RADIUS]
theme += [f"  --shadow-{row[0][10:]}: var(--{row[0]});" for row in SHADOW]
theme += [f"  --{n}: {v};" for n,v,_ in EASING]
theme += ["}"]
repo = raw.replace("do not edit by hand. */", "do not edit by hand.\n   Source: the SnugRead Design System artifact (tokens.json). */")
repo += "\n/* Tailwind v4: utilities read the theme variables above (bg-surface, text-ink-muted, rounded-xl, shadow-cover, font-display, text-display-lg...).\n   Durations and z-index have no Tailwind namespace: use duration-(--duration-base), z-(--z-modal). */\n"
repo += "@custom-variant dark (&:where([data-theme=\"dark\"], [data-theme=\"dark\"] *));\n"
repo += "@custom-variant theme-sepia (&:where([data-theme=\"sepia\"], [data-theme=\"sepia\"] *));\n"
repo += "\n".join(theme) + "\n"
pathlib.Path(OUT_REPO).parent.mkdir(parents=True, exist_ok=True)
pathlib.Path(OUT_REPO).write_text(repo)
print("ok", len(C), "colors")
