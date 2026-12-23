require "rails_helper"

RSpec.describe Books::TextExtractor, :library_roots do
  let(:library) { create(:library) }

  def book_for(path, format)
    create(:book, library: library, format: format, relative_path: Pathname(path).relative_path_from(Pathname(library.path)).to_s)
  end

  it "yields the text of each EPUB spine document" do
    path = sample_books.epub(Pathname(library.path).join("a.epub"), title: "Tale", author: "Ann", text: "The lighthouse keeper whistled.")
    text = described_class.each_chunk(book_for(path, "epub")).to_a.join("\n")

    expect(text).to include("The lighthouse keeper whistled.").and include("Tale, chapter 1")
    expect(text).not_to include("<p>")
  end

  it "yields the text layer of a PDF" do
    path = sample_books.pdf(Pathname(library.path).join("a.pdf"), title: "Zephyr")
    expect(described_class.each_chunk(book_for(path, "pdf")).to_a.join).to include("Zephyr - page 2")
  end

  it "reads only the first and last pages of a PDF when asked for its edges" do
    path = sample_books.pdf(Pathname(library.path).join("long.pdf"), title: "Zephyr", pages: 10)
    chunks = described_class.each_chunk(book_for(path, "pdf"), edges: 2).to_a

    expect(chunks).to eq([ 1, 2, 9, 10 ].map { "Zephyr - page #{_1}" })
  end

  it "yields the text of a PDF with a broken cross-reference table through pdftotext", skip: (Open3.capture2e("pdftotext", "-v").last.nil? rescue "pdftotext is not installed") do
    path = sample_books.pdf(Pathname(library.path).join("b.pdf"), title: "Zephyr", broken_xref: true)
    expect(described_class.each_chunk(book_for(path, "pdf")).to_a).to eq([ "Zephyr - page 1", "Zephyr - page 2", "Zephyr - page 3" ])
  end

  it "yields nothing for DRM protected EPUBs, comics, missing and corrupt files" do
    drm = build_epub(Pathname(library.path).join("drm.epub"), metadata: "<dc:title>X</dc:title>",
                     entries: { "META-INF/encryption.xml" => '<encryption><EncryptedData><CipherData><CipherReference URI="OEBPS/c.xhtml"/></CipherData></EncryptedData></encryption>' })
    sample_books.corrupt(Pathname(library.path).join("bad.epub"))
    comic = sample_books.cbz(Pathname(library.path).join("c.cbz"))

    [ [ drm, "epub" ], [ Pathname(library.path).join("bad.epub"), "epub" ], [ comic, "cbz" ], [ Pathname(library.path).join("gone.pdf"), "pdf" ] ].each do |path, format|
      expect(described_class.each_chunk(book_for(path, format)).to_a).to eq([])
    end
  end

  describe ".each_section" do
    it "gives every spine document, weighed like the reader does, with accented names and table of contents titles" do
      document = ->(text) { %(<html xmlns="http://www.w3.org/1999/xhtml"><body><p>#{text}</p></body></html>) }
      toc = %(<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><body><nav epub:type="toc"><ol><li><a href="%C3%A9t%C3%A9.xhtml#a">Été</a></li><li><a href="%C3%A9t%C3%A9.xhtml#b">Later</a></li></ol></nav></body></html>)
      path = build_epub(Pathname(library.path).join("s.epub"), metadata: "<dc:title>S</dc:title>",
                        manifest: %(<item id="nav" href="nav.xhtml" properties="nav"/><item id="a" href="%C3%A9t%C3%A9.xhtml"/><item id="n" href="notes.xhtml"/><item id="g" href="gone.xhtml"/></manifest>) +
                                  %(<spine><itemref idref="nav"/><itemref idref="a"/><itemref idref="n" linear="no"/><itemref idref="g"/></spine><manifest>),
                        entries: { "OEBPS/nav.xhtml" => toc, "OEBPS/été.xhtml" => document.("Summer"), "OEBPS/notes.xhtml" => document.("Note") })
      sections = described_class.each_section(book_for(path, "epub")).to_a

      expect(sections.map(&:to_h)).to eq([
        { href: "OEBPS/nav.xhtml", title: nil, size: toc.bytesize, text: nil },
        { href: "OEBPS/été.xhtml", title: "Été", size: document.("Summer").bytesize, text: "Summer" },
        { href: "OEBPS/notes.xhtml", title: nil, size: 0, text: nil },
        { href: "OEBPS/gone.xhtml", title: nil, size: 0, text: nil }
      ])
    end

    it "gives one section per PDF page, blank ones included" do
      path = sample_books.pdf(Pathname(library.path).join("p.pdf"), title: "Zephyr", pages: 3)
      blank = sample_books.pdf(Pathname(library.path).join("blank.pdf"), title: "Scan", pages: 2, text: false)

      expect(described_class.each_section(book_for(path, "pdf")).map { [ _1.href, _1.size, _1.text ] })
        .to eq([ [ "page=1", 1, "Zephyr - page 1" ], [ "page=2", 1, "Zephyr - page 2" ], [ "page=3", 0, "Zephyr - page 3" ] ])
      expect(described_class.each_section(book_for(blank, "pdf")).map(&:href)).to eq(%w[ page=1 page=2 ])
    end
  end
end
