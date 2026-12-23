require "rails_helper"

RSpec.describe Epub::Package do
  let(:dir) { Pathname(Dir.mktmpdir("snugread-epub")) }
  let(:source) { sample_books.epub(dir.join("book.epub"), title: "Emma", author: "Jane Austen") }

  after { FileUtils.rm_rf(dir) }

  def entries(path) = Zip::File.open(path.to_s) { |zip| zip.entries.to_h { [ _1.name, [ _1.compression_method, _1.get_input_stream.read ] ] } }

  it "round-trips: same entries and order, mimetype first and stored, untouched entries byte-identical" do
    output = dir.join("out.epub")
    described_class.open(source) { |package| package.replace("OEBPS/chapter1.xhtml", "changed"); package.write(output) }

    before = entries(source)
    after = entries(output)
    expect(after.keys).to eq(before.keys)
    expect(after.keys.first).to eq("mimetype")
    expect(after["mimetype"].first).to eq(Zip::Entry::STORED)
    expect(after["OEBPS/chapter1.xhtml"].last).to eq("changed")
    expect(after.except("OEBPS/chapter1.xhtml")).to eq(before.except("OEBPS/chapter1.xhtml"))
  end

  # CREngine, the engine of KOReader, does not open an EPUB that has some.
  it "writes no Zip64 field" do
    output = dir.join("out.epub")
    described_class.open(source) { |package| package.replace("OEBPS/chapter1.xhtml", "changed"); package.write(output) }
    expect(Zip::File.open(output.to_s) { |zip| zip.entries.flat_map { it.extra.keys } }).to be_empty
    expect(output.binread).not_to include("\x01\x00\x10\x00".b)
  end

  it "moves mimetype first when the source had it elsewhere" do
    shuffled = dir.join("shuffled.epub")
    Zip::OutputStream.open(shuffled.to_s) do |zip|
      zip.put_next_entry("a.txt"); zip.write "a"
      zip.put_next_entry("mimetype", nil, nil, Zip::Entry::STORED); zip.write "application/epub+zip"
    end
    output = dir.join("out.epub")
    described_class.open(shuffled) { _1.write(output) }

    expect(entries(output).keys).to eq(%w[ mimetype a.txt ])
  end

  it "refuses to overwrite its own source" do
    expect { described_class.open(source) { _1.write(source) } }.to raise_error(described_class::Error, /overwrite/)
  end

  it "refuses entries escaping the archive" do
    evil = dir.join("evil.epub")
    Zip::OutputStream.open(evil.to_s) { |zip| zip.put_next_entry("../evil.txt"); zip.write "x" }

    expect { described_class.open(evil) { } }.to raise_error(described_class::Error, /unsafe/)
  end

  it "caps the size of text entries" do
    described_class.open(source) { |package| expect { package.read("OEBPS/chapter1.xhtml", max: 10) }.to raise_error(described_class::TooLarge) }
  end

  it "reports a file that is not a zip" do
    junk = dir.join("junk.epub").tap { _1.write("not a zip at all") }
    expect { described_class.open(junk) { } }.to raise_error(described_class::Error)
  end
end
