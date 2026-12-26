require "rails_helper"

RSpec.describe Extractors::Cbz do
  it_behaves_like "a comic extractor", "cbz"

  # Many comics are zipped on Windows: "é" is one byte of an old code page, or UTF-8 that the zip does not declare.
  [ "Pok\x82mon/page1.png".b, "Pokémon/page1.png".b, "Pokémon/page1.png" ].each do |name|
    it "reads pages named #{name.inspect}" do
      path = Pathname(Dir.mktmpdir).join("accents.cbz")
      build_cbz(path, entries: { name => comic_page(1) })
      result = described_class.call(path.to_s)

      expect(result.page_count).to eq(1)
      expect(result.cover[:io].read).to eq(comic_page(1))
    ensure
      FileUtils.remove_entry(path.dirname)
    end
  end

  it "fails a password-protected zip as DRM protected" do
    path = Pathname(Dir.mktmpdir).join("locked.cbz")
    Zip::OutputStream.open(path.to_s, encrypter: Zip::TraditionalEncrypter.new("secret")) do |zip|
      zip.put_next_entry("page1.png")
      zip.write comic_page(1)
    end
    expect { described_class.call(path.to_s) }.to raise_error(Extractors::DrmProtected) { |e| expect(e.key).to eq(:archive_encrypted) }
  ensure
    FileUtils.remove_entry(path.dirname)
  end
end
