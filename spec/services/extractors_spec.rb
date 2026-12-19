require "rails_helper"

RSpec.describe Extractors do
  it "resolves extractors by format" do
    expect(described_class.for("epub")).to eq(Extractors::Epub)
    expect(described_class.for("mobi")).to eq(Extractors::Mobi)
    expect(described_class.for("azw3")).to eq(Extractors::Mobi)
    expect(described_class.for("cbz")).to eq(Extractors::Cbz)
    expect(described_class.for("cbr")).to eq(Extractors::Cbr)
  end

  it "builds results with empty defaults" do
    expect(described_class::Result.new).to have_attributes(title: nil, authors: [], subjects: [], cover: nil)
  end

  it "translates unreadable file messages at will" do
    error = Extractors::DrmProtected.new
    expect(error.message).to eq("The book is protected by DRM and cannot be read.")
    expect(error.translate(locale: :fr)).to include("DRM")
  end
end
