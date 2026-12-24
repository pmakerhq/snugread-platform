# Books as KOReader sees them, on disk, with the digests the import records.
module KoreaderBooks
  CHAPTERS = [
    "<p>One.</p>",
    "<h1>Two</h1>\n<div><p>First words.</p>\n<p>Some   spaced <b>bold</b> <i>text</i> after the caf\u00e9 \u{1F4D6} ends here.</p></div>",
    "<p>Last chapter.</p><p>The end.</p>"
  ].freeze

  def koreader_epub(library, name: "tale.epub", chapters: CHAPTERS, **attributes)
    ids = chapters.each_index.map { "c#{it + 1}" }
    path = Pathname(library.path).join(name)
    build_epub(path, metadata: "<dc:title>Tale</dc:title>",
      manifest: ids.map { %(<item id="#{it}" href="#{it}.xhtml" media-type="application/xhtml+xml"/>) }.join +
        "</manifest><spine>#{ids.map { %(<itemref idref="#{it}"/>) }.join}</spine><manifest>",
      entries: ids.zip(chapters).to_h { |id, body| [ "OEBPS/#{id}.xhtml", chapter(body) ] })
    koreader_book(library, name, **attributes)
  end

  def koreader_book(library, name, **attributes)
    path = Pathname(library.path).join(name)
    FileUtils.mkdir_p(path.dirname)
    path.binwrite("content of #{name}") unless path.exist?
    create(:book, library:, relative_path: name, format: BookFormat.from_extension(name), status: "ready",
                  file_size: path.size, checksum: Digest::SHA256.file(path).hexdigest, **attributes)
  end

  def chapter(body) = %(<?xml version="1.0"?>\n<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{body}</body></html>)
end

RSpec.configure { |config| config.include KoreaderBooks }
