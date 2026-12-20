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
end
