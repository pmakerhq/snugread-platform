require "rails_helper"

RSpec.describe Books::ReadingTime do
  def minutes(**attrs) = described_class.minutes_for(build(:book, **attrs))

  it "derives minutes from words, rounding up" do
    expect(minutes(word_count: 250)).to eq(1)
    expect(minutes(word_count: 251)).to eq(2)
    expect(minutes(word_count: 80_000)).to eq(320)
  end

  it "uses 15 seconds per comic page" do
    expect(minutes(format: "cbz", page_count: 21)).to eq(6)
  end

  it "uses 2 minutes per PDF page without text" do
    expect(minutes(format: "pdf", page_count: 10)).to eq(20)
  end

  it "times an image-only PDF like a comic" do
    expect(minutes(format: "pdf", page_count: 127, image_only: true)).to eq(32)
  end

  it "prefers the word count over the page count" do
    expect(minutes(format: "pdf", page_count: 10, word_count: 500)).to eq(2)
  end

  it "is nil without any count" do
    expect(minutes).to be_nil
  end

  describe ".pages_for" do
    it "returns the real page count for fixed-layout formats" do
      expect(described_class.pages_for(build(:book, format: "pdf", page_count: 12, word_count: 9000))).to eq([ 12, false ])
    end

    it "estimates pages from words for reflowable formats" do
      expect(described_class.pages_for(build(:book, word_count: 80_000))).to eq([ 320, true ])
    end

    it "is nil when unknown" do
      expect(described_class.pages_for(build(:book))).to be_nil
    end
  end
end
