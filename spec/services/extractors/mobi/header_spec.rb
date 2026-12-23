require "rails_helper"

RSpec.describe Extractors::Mobi::Header do
  # Record 0 built by hand: PalmDOC header, 232-byte MOBI header, EXTH block.
  # Offsets are counted from the start of record 0.
  def record_zero(exth: [], encryption: 0, encoding: 65001, flags: 0x40, length: 232, name: "Full Name", locale: 12)
    exth_block = if flags.anybits?(0x40)
      body = exth.map { |type, value| [ type, value.bytesize + 8 ].pack("NN") + value.b }.join
      "EXTH" + [ body.bytesize + 12, exth.size ].pack("NN") + body
    else
      ""
    end
    record = ([ 2, 0, 0, 1, 0, encryption, 0 ].pack("nnNnnnn") + [ "MOBI", length, 2, encoding ].pack("a4NNN")).b.ljust(16 + length, "\0".b)
    record[0x54, 8] = [ 16 + length + exth_block.bytesize, name.bytesize ].pack("NN")
    record[0x5C, 4] = [ locale ].pack("N")
    record[0x6C, 4] = [ 5 ].pack("N")
    record[0x80, 4] = [ flags ].pack("N")
    (record + exth_block + name).b
  end

  it "reads the PalmDOC and MOBI header fields" do
    header = described_class.new(record_zero(encryption: 2))
    expect(header).to have_attributes(encryption: 2, first_image: 5, full_name: "Full Name", locale_language: "fr")
    expect(header).to be_drm
  end

  # The first bytes of record 0 (headers, EXTH, full name) of two Project Gutenberg files converted by calibre:
  # checks the layout against another writer than the specs' own.
  it "reads the record 0 of real MOBI and KF8 files" do
    mobi = described_class.new(file_fixture("mobi/pg13951_mobi_record0.bin").binread)
    expect(mobi).to have_attributes(full_name: "Les trois mousquetaires", locale_language: "fr", first_image: 461)
    expect(mobi.texts(100)).to eq([ "Alexandre Dumas", "Auguste Maquet" ])

    kf8 = described_class.new(file_fixture("mobi/pg1342_kf8_record0.bin").binread)
    expect(kf8).to have_attributes(full_name: "Pride and Prejudice", locale_language: "en", first_image: 271)
    expect(kf8.texts(100)).to eq([ "Jane Austen" ])
  end

  it "groups EXTH records by type and keeps duplicates in order" do
    header = described_class.new(record_zero(exth: [ [ 100, "Jane" ], [ 100, "Marie" ], [ 201, [ 3 ].pack("N") ] ]))
    expect(header.texts(100)).to eq(%w[Jane Marie])
    expect(header.integer(201)).to eq(3)
    expect(header.integer(202)).to be_nil
    expect(header.texts(999)).to eq([])
  end

  it "decodes CP1252 text to UTF-8" do
    header = described_class.new(record_zero(encoding: 1252, exth: [ [ 100, "Ren\xE9e".b ] ]))
    expect(header.texts(100)).to eq([ "Renée" ])
  end

  it "ignores EXTH when the flag is not set" do
    expect(described_class.new(record_zero(flags: 0, exth: [ [ 100, "x" ] ])).exth).to be_empty
  end

  it "rejects malformed input" do
    good = record_zero(exth: [ [ 100, "Jane" ] ])
    [ "", good.byteslice(0, 20), good.dup.tap { _1[16, 4] = "XXXX" }, good.byteslice(0, 250),
      record_zero(exth: [ [ 100, "Jane" ] ]).dup.tap { _1[16 + 232 + 12 + 4, 4] = [ 4 ].pack("N") } ].each do |bytes|
      expect { described_class.new(bytes) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:mobi_malformed) }
    end
  end
end
