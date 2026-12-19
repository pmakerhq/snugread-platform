require "rails_helper"

RSpec.describe Book do
  describe "reading time" do
  it "recomputes estimated_reading_minutes when counts change" do
    book = create(:book)
    expect(book.estimated_reading_minutes).to be_nil

    book.update!(word_count: 5000)
    expect(book.estimated_reading_minutes).to eq(20)

    book.update!(word_count: 25_000)
    expect(book.estimated_reading_minutes).to eq(100)
  end

  it "fills a missing value on save even when counts did not change" do
    book = create(:book, format: "pdf", page_count: 10)
    book.update_column(:estimated_reading_minutes, nil)

    book.update!(status: :ready)
    expect(book.estimated_reading_minutes).to eq(20)
  end

  describe "scopes" do
    let!(:short) { create(:book, word_count: 250 * 60) }
    let!(:edge) { create(:book, word_count: 250 * 120) }
    let!(:medium) { create(:book, word_count: 250 * 360) }
    let!(:long) { create(:book, word_count: 250 * 361) }
    before { create(:book) } # unknown length

    it "buckets by reading time" do
      expect(described_class.short).to contain_exactly(short)
      expect(described_class.medium).to contain_exactly(edge, medium)
      expect(described_class.long).to contain_exactly(long)
    end

    it "filters by range" do
      expect(described_class.reading_time_between(60, 120)).to contain_exactly(short, edge)
    end
  end
  end
end
