require "rails_helper"

RSpec.describe Comics::CbzWriter, :library_roots do
  let(:library) { create(:library) }
  let(:source) { Pathname(library.path).join("a.cbr") }
  let(:target) { roots_dir.join("out.cbz") }
  let(:book) { create(:book, library:, relative_path: "a.cbr", format: "cbr", status: "ready") }

  before { allow(Comics::Archive).to receive(:cache_root).and_return(roots_dir.join("cache")) }

  it "keeps the page numbers of the web reader, the image bytes and ComicInfo.xml", :aggregate_failures do
    info = comic_info("<Title>Moonbase</Title><Manga>YesAndRightToLeft</Manga>")
    build_cbr(source, info:, entries: { "page10.PNG" => comic_page(10), "page2.png" => comic_page(2), "notes.txt" => "x" })
    described_class.call(book, target)

    entries = Zip::File.open(target.to_s) { |zip| zip.entries.to_h { [ _1.name, zip.read(_1) ] } }
    expect(entries).to eq("ComicInfo.xml" => info, "0001.png" => comic_page(2), "0002.png" => comic_page(10))
    expect(BookFormat.detect(target)).to eq("cbz")
  end

  it "stops above the size limit" do
    build_cbr(source)
    stub_const("Comics::Archive::MAX_EXTRACTED_BYTES", 10)

    expect { described_class.call(book, target) }.to raise_error(Extractors::UnreadableFile) { expect(_1.key).to eq(:archive_too_large) }
  end

  it "refuses an encrypted archive" do
    build_cbr(source, encrypted: true)

    expect { described_class.call(book, target) }.to raise_error(Extractors::DrmProtected)
  end
end
