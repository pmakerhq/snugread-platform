require "rails_helper"

RSpec.describe Epub::MobiConverter, :library_roots do
  let(:library) { create(:library) }
  let(:target) { roots_dir.join("out.epub") }

  def book(name)
    path = Pathname(library.path).join(name)
    block_given? ? yield(path) : FileUtils.cp(file_fixture("conversion/#{name}"), path)
    create(:book, library:, relative_path: name, format: BookFormat.from_extension(name), status: "ready")
  end

  def convert(...) = described_class.call(book(...), target)

  # { name => XHTML }
  def pages
    Zip::File.open(target.to_s) { |zip| zip.glob("**/*.{html,xhtml}").to_h { [ _1.name, zip.read(_1).force_encoding("UTF-8") ] } }
  end

  # Public-domain excerpts, see spec/fixtures/files/conversion/README.md. The KF8 half wins in a file holding both.
  { "alice.azw3" => /part0001/, "both.mobi" => /part0001/, "alice.mobi" => /book/ }.each do |name, page_name|
    it "converts #{name} into a readable EPUB with its whole text and its images", :aggregate_failures do
      convert(name)

      expect(BookFormat.detect(target)).to eq("epub")
      expect(File.binread(target, 58)).to end_with("mimetypeapplication/epub+zip") # first, stored, no extra field
      expect(Extractors::Epub.call(target)).to have_attributes(title: "Alice", authors: [ include(name: "Carroll") ], cover: be_present)
      expect(pages.keys).to include(page_name)
      expect(pages.values).to all(satisfy { Nokogiri::XML(_1, &:strict).root.namespace.href == described_class::XHTML })
      expect(pages.values.join).to include("Alice was beginning to get very tired", "“Curiouser and curiouser!”", "queer-looking party", "image000")
    end
  end

  it "keeps the chapter links of a MOBI 6 book and turns its Kindle markup into CSS", :aggregate_failures do
    convert("alice.mobi")

    page = Nokogiri::XML(pages.fetch("book.html")).remove_namespaces!
    targets = page.xpath("//a/@href").map { _1.value.delete_prefix("#") }
    expect(targets.size).to eq(3)
    expect(targets).to all(satisfy { page.at_xpath("//*[@id='#{_1}']") })
    expect(page.xpath("//font | //p[@height]")).to be_empty
    expect(Zip::File.open(target.to_s) { _1.read("styles.css") }).to include("text-indent")
  end

  it "reads the text of a Windows-1252 book as such" do
    convert("old.mobi") do |path|
      bytes = file_fixture("conversion/alice.mobi").binread
      bytes[bytes.unpack1("@78N") + 28, 4] = [ 1252 ].pack("N") # UTF-8 text now declared as Windows-1252
      path.binwrite(bytes)
    end

    expect(pages.fetch("book.html")).to include("â€œCuriouser")
  end

  it "rewrites pages that are not well-formed", :aggregate_failures do
    html = %(<html><head><title/></head><body><p>One<br>two&nbsp;<o:p x"y="1">three</o:p><a id="here"/><p>Four\u0001 <b>five</body></html>)
    fixed = described_class.new("in", "out").send(:well_formed, html)

    root = Nokogiri::XML(fixed, &:strict).root
    expect(root.namespace.href).to eq(described_class::XHTML)
    expect(root.text).to include("One", "three", "Four five")
    expect(root.at_css("#here").children).to be_empty
  end

  it "reports DRM and never runs the tool" do
    allow(Process).to receive(:spawn)

    expect { convert("locked.azw3") { sample_books.mobi(_1, encryption: 2) } }.to raise_error(Extractors::DrmProtected)
    expect(Process).not_to have_received(:spawn)
  end

  it "reports a damaged file" do
    expect { convert("bad.azw3") { |path| path.binwrite(file_fixture("conversion/alice.azw3").binread.tap { _1[3000..] = "\xFF".b * 2000 }) } }
      .to raise_error(Extractors::UnreadableFile)
  end

  it "stops a conversion that takes too long, and leaves nothing behind", :aggregate_failures do
    stub_const("#{described_class}::TIMEOUT", 0.001)

    expect { convert("alice.azw3") }.to raise_error(Extractors::UnreadableFile) { expect(_1.key).to eq(:conversion_timeout) }
    expect(roots_dir.glob("unpack-*")).to be_empty
  end

  it "stops above the size limit" do
    stub_const("#{described_class}::MAX_BYTES", 100)

    expect { convert("alice.azw3") }.to raise_error(Extractors::UnreadableFile)
  end

  it "gives the same bytes every time" do
    checksums = Array.new(2) { described_class.call(Book.first || book("alice.azw3"), target) && Digest::SHA256.file(target).hexdigest }

    expect(checksums.uniq.size).to eq(1)
  end
end
