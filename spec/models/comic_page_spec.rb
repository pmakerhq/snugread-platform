require "rails_helper"

# == Schema Information
#
# Table name: comic_pages
#
#  id               :integer          not null, primary key
#  dhash            :string(16)       not null
#  entry_name       :string           not null
#  position         :integer          not null
#  repeated_in_book :boolean          default(FALSE), not null
#  sha256           :string(64)       not null
#  uniform          :boolean          default(FALSE), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  book_id          :integer          not null
#
# Indexes
#
#  index_comic_pages_on_book_id_and_position  (book_id,position) UNIQUE
#  index_comic_pages_on_dhash                 (dhash)
#  index_comic_pages_on_sha256                (sha256)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#
RSpec.describe ComicPage do
  let(:series) { Series.create!(name: "Cycle #{SecureRandom.hex(3)}") }

  def volume(dhash, uniform: false, removed: false, series: self.series)
    book = create(:book, series:, format: "cbz", removed_at: (Time.current if removed))
    book.comic_pages.create!(position: 1, entry_name: "1.png", sha256: "a" * 64, dhash:, uniform:)
    book
  end

  it "counts volumes sharing a page, from 3 volumes" do
    3.times { volume("ab" * 8) }
    2.times { volume("cd" * 8) }
    expect(described_class.recurring_in_series(series.id)).to eq("ab" * 8 => 3)
  end

  it "ignores removed books and uniform pages" do
    2.times { volume("ab" * 8) }
    volume("ab" * 8, removed: true)
    3.times { volume("00" * 8, uniform: true) }
    expect(described_class.recurring_in_series(series.id)).to be_empty
  end

  it "stays within the series" do
    2.times { volume("ab" * 8) }
    volume("ab" * 8, series: Series.create!(name: "Cycle #{SecureRandom.hex(3)}"))
    expect(described_class.recurring_in_series(series.id)).to be_empty
  end

  it "is deleted with its book" do
    book = volume("ab" * 8)
    expect { book.destroy }.to change(described_class, :count).by(-1)
  end
end
