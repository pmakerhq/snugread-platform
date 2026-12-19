require "rails_helper"

RSpec.describe Epub::Repair do
  let(:dir) { Pathname(Dir.mktmpdir("snugread-epub")) }
  let(:source) { sample_books.epub(dir.join("book.epub"), title: "Emma", author: "Jane Austen", text: EpubDefects::CAFE) }
  let(:output) { dir.join("repaired.epub").to_s }

  after { FileUtils.rm_rf(dir) }

  def repair(language: "en") = described_class.call(source, output:, language:)
  def entries(path) = Zip::File.open(path.to_s) { |zip| zip.entries.to_h { [ _1.name, _1.get_input_stream.read ] } }

  it "transcodes to UTF-8 and declares it" do
    break_encoding(source)

    result = repair

    expect(result[:fixes].map(&:code)).to eq(%w[ encoding_declaration ])
    text = entry_text(output, "OEBPS/chapter3.xhtml")
    expect(text).to start_with('<?xml version="1.0" encoding="UTF-8"?>').and include(EpubDefects::CAFE)
    expect(result[:remaining]).to be_empty
  end

  it "keeps valid UTF-8 and converts only stray bytes of mixed content" do
    mixed = %(<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="ISO-8859-1"/></head><body><p>#{EpubDefects::CAFE} / ).b + "caf\xE9".b + "</p></body></html>".b
    rewrite_epub(source) { |package| package.replace("OEBPS/chapter1.xhtml", mixed) }

    repair

    text = entry_text(output, "OEBPS/chapter1.xhtml")
    expect(text).to include("#{EpubDefects::CAFE} / caf\u00E9").and include('<meta charset="UTF-8"/>')
  end

  it "fixes case mismatches, drops dead anchors and removes dead entries, keeping playOrder consistent" do
    break_toc(source)

    result = repair

    ncx = Nokogiri::XML(entry_text(output, "OEBPS/toc.ncx")).remove_namespaces!
    expect(ncx.xpath("//content/@src").map(&:value)).to eq(%w[ chapter1.xhtml chapter2.xhtml chapter3.xhtml ])
    expect(ncx.xpath("//navPoint/@playOrder").map(&:value)).to eq(%w[ 1 2 3 ])
    expect(entry_text(output, "OEBPS/nav.xhtml")).to include('href="chapter1.xhtml"')
    expect(result[:fixes].count { _1.code == "broken_toc_link" }).to eq(4)
    expect(result[:remaining]).to be_empty
  end

  it "promotes the children of a removed entry" do
    rewrite_epub(source) do |package|
      ncx = package.read("OEBPS/toc.ncx").force_encoding("UTF-8")
        .sub(%r{<navPoint id="n1" playOrder="1">(.*?)<content src="chapter1.xhtml"/></navPoint>}m,
             '<navPoint id="n1" playOrder="1"><navLabel><text>Dead</text></navLabel><content src="gone.xhtml"/>' \
             '<navPoint id="n8" playOrder="2"><navLabel><text>Child</text></navLabel><content src="chapter1.xhtml"/></navPoint></navPoint>')
      package.replace("OEBPS/toc.ncx", ncx)
    end

    repair

    ncx = Nokogiri::XML(entry_text(output, "OEBPS/toc.ncx")).remove_namespaces!
    top_level = ncx.xpath("//navMap/navPoint/navLabel/text").map(&:text)
    expect(top_level).to include("Child")
    expect(top_level).not_to include("Dead")
    expect(ncx.xpath("//navPoint").map { _1["playOrder"] }).to eq(%w[ 1 2 3 ])
  end

  it "adds the language when given" do
    remove_language(source)

    result = repair(language: "fr")

    expect(entry_text(output, "OEBPS/content.opf")).to include("<dc:language>fr</dc:language>")
    expect(result[:fixes].map(&:code)).to eq(%w[ missing_language ])
    expect(result[:remaining]).to be_empty
  end

  it "leaves a missing language in remaining when none is known" do
    remove_language(source)

    result = repair(language: nil)

    expect(result[:fixes]).to be_empty
    expect(result[:remaining].map(&:code)).to eq(%w[ missing_language ])
  end

  it "rezips with mimetype first and stored, and untouched entries byte-identical" do
    break_encoding(source)
    break_toc(source)
    remove_language(source)

    repair

    names = Zip::File.open(output) { |zip| zip.entries.map { [ _1.name, _1.compression_method ] } }
    expect(names.first).to eq([ "mimetype", Zip::Entry::STORED ])
    original = entries(source)
    repaired = entries(output)
    expect(repaired.keys).to eq(original.keys)
    changed = %w[ OEBPS/chapter3.xhtml OEBPS/toc.ncx OEBPS/nav.xhtml OEBPS/content.opf ]
    expect(repaired.except(*changed)).to eq(original.except(*changed))
  end

  it "never touches the source file" do
    break_toc(source)
    before = Digest::SHA256.file(source).hexdigest

    repair

    expect(Digest::SHA256.file(source).hexdigest).to eq(before)
  end

  it "is idempotent: repairing a repaired file fixes nothing" do
    break_encoding(source)
    break_toc(source)
    remove_language(source)
    repair
    again = dir.join("again.epub").to_s

    result = described_class.call(output, output: again, language: "en")

    expect(result[:fixes]).to be_empty
  end
end
