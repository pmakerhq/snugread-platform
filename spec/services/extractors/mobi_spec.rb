require "rails_helper"

RSpec.describe Extractors::Mobi do
  let(:dir) { Pathname(Dir.mktmpdir) }

  after { FileUtils.remove_entry(dir) }

  def extract(name = "book.mobi", **options)
    described_class.call(sample_books.mobi(dir.join(name), **options))
  end

  def malformed = raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:mobi_malformed) }

  it "is registered for mobi and azw3" do
    expect(Extractors.for("mobi")).to eq(described_class)
    expect(Extractors.for("azw3")).to eq(described_class)
  end

  it "reads metadata and cover from a MOBI" do
    result = extract(title: "The Gate of Vale", authors: [ "Roy, Bastien", "Ada Marlowe", "ada marlowe" ], publisher: "Snug Press",
                     language: "fr", isbn: "978-0-306-40615-7", description: "<p>Hello <b>world</b></p>",
                     subjects: %w[Fantasy Adventure], published: "2010-05-01T00:00:00+00:00")
    expect(result).to have_attributes(title: "The Gate of Vale", language: "fr", publisher: "Snug Press", isbn: "9780306406157",
                                      description: "Hello world", subjects: %w[Fantasy Adventure], published_on: Date.new(2010, 5, 1))
    expect(result.authors).to eq([ { name: "Bastien Roy", sort_name: "Roy, Bastien", role: "author" },
                                   { name: "Ada Marlowe", sort_name: "Marlowe, Ada", role: "author" } ])
    expect(result.cover).to include(filename: "cover.jpg", content_type: "image/jpeg")
    expect(result.cover[:io].read.bytesize).to be > 100
  end

  it "reads an AZW3 the same way" do
    expect(extract("book.azw3", title: "Azw").title).to eq("Azw")
  end

  it "ignores an ASIN in EXTH 104 and bad dates" do
    result = extract(isbn: "B00ABCDEFG", published: "garbage")
    expect(result).to have_attributes(isbn: nil, published_on: nil)
  end

  it "falls back to the full name when EXTH 503 is missing, and to the locale for the language" do
    result = extract(with_exth: false)
    expect(result).to have_attributes(title: "Sample Mobi", authors: [], language: "en", cover: nil)
  end

  it "uses the PalmDB name when the full name is empty" do
    path = sample_books.mobi(dir.join("a.mobi"), title: "Old_Name", with_exth: false)
    bytes = path.binread
    record0_start = bytes.byteslice(78, 4).unpack1("N")
    bytes[record0_start + 16 + 0x58, 4] = [ 0 ].pack("N")
    path.binwrite(bytes)
    expect(described_class.call(path).title).to eq("Old_Name")
    expect(described_class.call(path).title.encoding).to eq(Encoding::UTF_8)
  end

  it "converts CP1252 text" do
    expect(extract(encoding: 1252, title: "Ren\u00E9e", authors: [ "Zo\u00E9 Dupont" ])).to have_attributes(title: "Renée")
  end

  describe "cover" do
    it "is nil without a cover offset, with the none marker, or past the last record" do
      expect(extract(cover_offset: nil).cover).to be_nil
      expect(extract(cover_offset: 0xFFFFFFFF).cover).to be_nil
      expect(extract(cover_offset: 99).cover).to be_nil
    end

    it "falls back to the thumbnail offset (EXTH 202)" do
      result = extract(cover_offset: 99, exth: [ [ 202, [ 0 ].pack("N") ] ])
      expect(result.cover).to include(content_type: "image/jpeg")
    end
  end

  describe "DRM" do
    it "raises DrmProtected when the encryption type is set" do
      expect { extract(encryption: 2) }.to raise_error(Extractors::DrmProtected)
    end
  end

  describe "malformed files" do
    it "rejects a truncated file" do
      path = sample_books.mobi(dir.join("cut.mobi"))
      [ 10, 100, 200 ].each do |size|
        File.truncate(path, size)
        expect { described_class.call(path) }.to malformed
      end
    end

    it "rejects a wrong PalmDB type" do
      path = sample_books.mobi(dir.join("wrong.mobi"))
      bytes = path.binread
      bytes[60, 8] = "TEXtREAd"
      path.binwrite(bytes)
      expect { described_class.call(path) }.to malformed
    end

    it "rejects a record offset past the end of the file" do
      path = sample_books.mobi(dir.join("off.mobi"))
      bytes = path.binread
      bytes[78 + 8, 4] = [ bytes.bytesize + 10 ].pack("N")
      path.binwrite(bytes)
      expect { described_class.call(path) }.to malformed
    end

    it "never raises anything else on random garbage" do
      path = dir.join("junk.mobi")
      10.times do |seed|
        junk = Random.new(seed).bytes(400)
        junk[60, 8] = "BOOKMOBI"
        path.binwrite(junk)
        expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile)
      end
    end
  end
end
