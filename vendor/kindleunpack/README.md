# KindleUnpack (vendored)

Unmodified copy of the `lib/` folder of https://github.com/kevinhendricks/KindleUnpack at commit
`bf0ca6ece4e73494625e7950be3e259b6260774c` (2026-05-21), licensed under GPL-3.0 (see `COPYING.txt`).

It is run as a separate process by `Epub::MobiConverter`. Why this tool, and why it is vendored:
`docs/decisions/0002-readable-files.md`. To update it, copy `lib/*.py` and `COPYING.txt` from a newer commit,
change the commit above and run `bin/rspec spec/services/epub/mobi_converter_spec.rb`. Never edit the copied files.
