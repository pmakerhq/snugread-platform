require "rails_helper"

RSpec.describe Extractors::Cbr do
  before { skip "bsdtar (libarchive-tools) is not installed" unless system("bsdtar --version", out: File::NULL, err: File::NULL) }

  it_behaves_like "a comic extractor", "cbr"

  it "fails a password-protected RAR as DRM protected" do
    path = Pathname(Dir.mktmpdir).join("locked.cbr")
    build_cbr(path, encrypted: true)
    expect { described_class.call(path.to_s) }.to raise_error(Extractors::DrmProtected) { |e| expect(e.key).to eq(:archive_encrypted) }
  ensure
    FileUtils.remove_entry(path.dirname)
  end

  it "fails a multi-volume RAR with a clear message" do
    path = Pathname(Dir.mktmpdir).join("part.cbr")
    build_cbr(path, volume: true)
    expect { described_class.call(path.to_s) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:archive_multivolume) }
  ensure
    FileUtils.remove_entry(path.dirname)
  end
end
