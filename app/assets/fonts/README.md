# Fonts

Self-hosted woff2 files (Latin subset), all under the SIL Open Font License 1.1. The app never calls Google Fonts.

| File | Family | Upstream |
| --- | --- | --- |
| `young-serif-400.woff2` | Young Serif | https://github.com/noirblancrouge/YoungSerif |
| `atkinson-hyperlegible-next-*.woff2` | Atkinson Hyperlegible Next | https://github.com/googlefonts/atkinson-hyperlegible-next |
| `atkinson-hyperlegible-mono-400.woff2` | Atkinson Hyperlegible Mono | https://github.com/googlefonts/atkinson-hyperlegible-next-mono |
| `newsreader-*.woff2` | Newsreader | https://github.com/productiontype/Newsreader |
| `opendyslexic-400.woff2` | OpenDyslexic | https://github.com/antijingoist/opendyslexic |

Files come from the matching `@fontsource/*` npm packages, which repackage the upstream releases without changes to the glyphs.

`public/fonts/` holds copies of `young-serif-400`, `atkinson-hyperlegible-next-400` and `-600` for the static error pages (`public/4xx.html`, `public/500.html`), which load without the asset pipeline. Keep them in sync when a file here changes.
