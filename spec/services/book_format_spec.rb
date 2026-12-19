require "rails_helper"

RSpec.describe BookFormat do
  let(:dir) { Pathname(Dir.mktmpdir("snugread-formats")) }

  after { FileUtils.rm_rf(dir) }

  def detect(path) = described_class.detect(path.to_s)

  it "detects generated books by content" do
    {
      sample_books.epub(dir.join("a.epub"), title: "A", author: "B") => "epub",
      sample_books.pdf(dir.join("a.pdf"), title: "A") => "pdf",
      sample_books.cbz(dir.join("a.cbz")) => "cbz",
      sample_books.cbr(dir.join("a.cbr")) => "cbr",
      sample_books.mobi(dir.join("a.mobi")) => "mobi",
      sample_books.mobi(dir.join("a.azw3")) => "azw3"
    }.each { |path, format| expect(detect(path)).to eq(format), "#{path.basename} should be #{format}" }
  end

  it "trusts content over the extension" do
    renamed = sample_books.epub(dir.join("really-an-epub.pdf"), title: "A", author: "B")
    expect(detect(renamed)).to eq("epub")
  end

  it "returns nil for unknown content, empty files and archives without images" do
    dir.join("notes.epub").write("just text")
    dir.join("empty.pdf").write("")
    Zip::OutputStream.open(dir.join("docs.cbz").to_s) { |zip| zip.put_next_entry("readme.txt"); zip.write "hi" }

    expect(%w[ notes.epub empty.pdf docs.cbz ].map { |name| detect(dir.join(name)) }).to all(be_nil)
  end

  it "returns nil for a truncated zip" do
    path = sample_books.epub(dir.join("cut.epub"), title: "A", author: "B")
    path.binwrite(path.binread.byteslice(0, 100))
    expect(detect(path)).to be_nil
  end

  it "filters by extension" do
    expect(described_class.book_extension?("x.EPUB")).to be(true)
    expect(described_class.book_extension?("x.epub.part")).to be(false)
    expect(described_class.book_extension?("x.txt")).to be(false)
  end
end
