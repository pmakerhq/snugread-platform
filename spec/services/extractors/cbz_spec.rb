require "rails_helper"

RSpec.describe Extractors::Cbz do
  it_behaves_like "a comic extractor", "cbz"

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
