require "rails_helper"

RSpec.describe Extractors::ComicArchive do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:png) { comic_page(1) }

  after { FileUtils.remove_entry(dir) }

  describe ".pages" do
    let(:entries) do
      {
        "page10.png" => png, "page2.PNG" => png, "page1.jpg" => png, "__MACOSX/page0.png" => png, ".hidden.png" => png,
        "dir/._page5.png" => png, "Thumbs.db" => "x", "notes.txt" => "x", "folder/" => ""
      }
    end

    it "lists images in natural order and ignores junk, identically for CBZ and CBR" do
      cbz = build_cbz(dir.join("a.cbz"), entries:)
      cbr = build_cbr(dir.join("a.cbr"), entries: entries.reject { |name, _| name.end_with?("/") })

      expect(described_class.pages(cbz)).to eq(%w[page1.jpg page2.PNG page10.png])
      expect(described_class.pages(cbr)).to eq(described_class.pages(cbz))
    end

    it "sorts the full path, nested folders included" do
      cbz = build_cbz(dir.join("n.cbz"), entries: { "Issue 2/001.png" => png, "Issue 10/001.png" => png, "Issue 1/002.png" => png, "Issue 1/001.png" => png })
      expect(described_class.pages(cbz)).to eq([ "Issue 1/001.png", "Issue 1/002.png", "Issue 2/001.png", "Issue 10/001.png" ])
    end
  end

  describe "limits" do
    it "refuses an entry over the size limit" do
      stub_const("Extractors::ComicArchive::MAX_ENTRY_BYTES", 10)
      expect { Extractors::Cbz.call(build_cbz(dir.join("big.cbz"))) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:entry_too_large) }
    end

    it "refuses too many entries" do
      stub_const("Extractors::ComicArchive::MAX_ENTRIES", 2)
      expect { Extractors::Cbz.call(build_cbz(dir.join("many.cbz"))) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:archive_too_many_entries) }
    end

    it "refuses a CBR entry over the size limit while reading it" do
      stub_const("Extractors::ComicArchive::MAX_ENTRY_BYTES", 10)
      expect { Extractors::Cbr.call(build_cbr(dir.join("big.cbr"))) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:entry_too_large) }
    end
  end
end
