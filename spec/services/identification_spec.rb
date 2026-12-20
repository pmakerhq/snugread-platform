require "rails_helper"

RSpec.describe Identification, :library_roots do
  let(:library) { create(:library) }
  let(:isbn) { EnrichmentStubs::ISBN }
  let(:bin) { Dir.mktmpdir }

  def book_for(path, format, **attributes)
    create(:book, library:, format:, relative_path: Pathname(path).relative_path_from(Pathname(library.path)).to_s, **attributes)
  end

  def comic(pages)
    book_for(build_cbz(Pathname(library.path).join("scan-#{pages.size}-#{SecureRandom.hex(2)}.cbz"), entries: pages.each_with_index.to_h { |bytes, i| [ "p#{i + 1}.png", bytes ] }), "cbz")
  end

  # A fake tesseract printing text for every page, first on PATH.
  def stub_tesseract(text, dir)
    File.write(File.join(dir, "tesseract"), <<~SH)
      #!/bin/sh
      if [ "$1" = "--list-langs" ]; then printf 'List of available languages (2):\\neng\\nfra\\n'; exit 0; fi
      printf '%s\\n' '#{text}'
    SH
    File.chmod(0o755, File.join(dir, "tesseract"))
  end


  around do |example|
    path = ENV["PATH"]
    ENV["PATH"] = "#{bin}#{File::PATH_SEPARATOR}#{path}"
    example.run
  ensure
    ENV["PATH"] = path
    FileUtils.rm_rf(bin)
  end

  it "finds the ISBN printed on the copyright page of an EPUB" do
    path = sample_books.epub(Pathname(library.path).join("a.epub"), title: "Tale", author: "Ann", text: "© Snug Press. ISBN 978-0-14-143951-8")

    expect(described_class.call(book_for(path, "epub"))).to eq(described_class::Result.new(isbn:, evidence: "isbn_text", position: nil))
  end

  it "reads the barcode on the back cover of a scanned comic" do
    skip "zbarimg not installed" unless described_class.available?("zbarimg")

    expect(described_class.call(comic([ textured_page(1), textured_page(2), barcode_page(isbn) ])))
      .to eq(described_class::Result.new(isbn:, evidence: "isbn_barcode", position: nil))
  end

  it "recognizes the ISBN, else a series position, on scanned pages" do
    stub_tesseract("Dépôt légal : 2005 ISBN 978-0-14-143951-8", bin)
    expect(described_class.call(comic([ textured_page(1), textured_page(2) ]))).to have_attributes(isbn:, evidence: "ocr")

    stub_tesseract("ASTERIX Tome 12", bin)
    expect(described_class.call(comic([ textured_page(3) ]))).to have_attributes(isbn: nil, evidence: "ocr", position: 12)
  end

  it "renders the pages of a scanned PDF for OCR" do
    skip "pdftoppm not installed" unless described_class.available?("pdftoppm")
    stub_tesseract("ISBN 978-0-14-143951-8", bin)
    path = sample_books.pdf(Pathname(library.path).join("scan.pdf"), title: "Scan", pages: 2, text: false)

    expect(described_class.call(book_for(path, "pdf", image_only: true, page_count: 2))).to have_attributes(isbn:, evidence: "ocr")
  end

  it "skips a step whose tool is not installed, with a log line" do
    ENV["PATH"] = bin
    allow(Rails.logger).to receive(:info).and_call_original

    expect(described_class.call(comic([ barcode_page(isbn) ]))).to be_nil
    expect(Rails.logger).to have_received(:info).with(/zbarimg not installed/)
    expect(Rails.logger).to have_received(:info).with(/tesseract not installed/)
  end

  it "never scans the pages of a book with a text layer" do
    path = sample_books.pdf(Pathname(library.path).join("text.pdf"), title: "Plain")
    allow(described_class).to receive(:barcode)

    expect(described_class.call(book_for(path, "pdf", page_count: 3))).to be_nil
    expect(described_class).not_to have_received(:barcode)
  end
end
