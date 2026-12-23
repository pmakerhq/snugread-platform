require "rails_helper"

# == Schema Information
#
# Table name: comic_settings
#
#  id               :integer          not null, primary key
#  direction        :string
#  layout           :string
#  standalone_pages :json             not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  book_id          :integer
#  series_id        :integer
#  user_id          :integer          not null
#
# Indexes
#
#  index_comic_settings_on_book_id                (book_id)
#  index_comic_settings_on_series_id              (series_id)
#  index_comic_settings_on_user_id_and_book_id    (user_id,book_id) UNIQUE
#  index_comic_settings_on_user_id_and_series_id  (user_id,series_id) UNIQUE
#
# Foreign Keys
#
#  book_id    (book_id => books.id) ON DELETE => cascade
#  series_id  (series_id => series.id) ON DELETE => cascade
#  user_id    (user_id => users.id) ON DELETE => cascade
#
RSpec.describe ComicSetting, :library_roots do
  let(:library) { create(:library) }
  let(:user) { create(:user) }
  let(:series) { Series.create!(name: "Saga") }

  def comic(name, series: nil, manga: nil)
    build_cbz(Pathname(library.path).join(name), info: manga && comic_info("<Manga>#{manga}</Manga>"))
    create(:book, library:, series:, relative_path: name, format: "cbz", status: "ready", checksum: SecureRandom.hex(32))
  end

  def settings(book, reader = user) = described_class.for(user: reader, book:)

  it "starts with one page, from left to right" do
    expect(settings(comic("a.cbz"))).to eq(direction: "ltr", layout: "single", standalone_pages: [])
  end

  it "takes the direction from the file, only when the file states it" do
    expect(settings(comic("a.cbz", manga: "YesAndRightToLeft"))[:direction]).to eq("rtl")
    expect(settings(comic("b.cbz", manga: "Yes"))[:direction]).to eq("ltr")
    expect(settings(comic("c.cbz", manga: "No"))[:direction]).to eq("ltr")
  end

  it "reads from left to right when the file is missing or damaged" do
    book = comic("a.cbz", manga: "YesAndRightToLeft")
    File.write(book.absolute_path, "not an archive")
    expect(settings(book)[:direction]).to eq("ltr")
    File.delete(book.absolute_path)
    expect(settings(book)[:direction]).to eq("ltr")
  end

  it "keeps what the user chose for the whole series, over the file" do
    first = comic("1.cbz", series:, manga: "YesAndRightToLeft")
    second = comic("2.cbz", series:, manga: "YesAndRightToLeft")
    described_class.save_for!(user:, book: first, direction: "ltr", layout: "double")

    expect(settings(second)).to include(direction: "ltr", layout: "double")
    expect(settings(comic("other.cbz"))).to include(layout: "single")
    expect(settings(second, create(:user))).to include(direction: "rtl", layout: "single")
  end

  it "leaves the direction to the file when only the layout was chosen" do
    described_class.save_for!(user:, book: comic("1.cbz", series:), layout: "scroll")

    expect(settings(comic("2.cbz", series:, manga: "YesAndRightToLeft"))).to include(direction: "rtl", layout: "scroll")
  end

  it "keeps the standalone pages for the book alone, sorted and unique" do
    first = comic("1.cbz", series:)
    described_class.save_for!(user:, book: first, standalone_pages: [ 9, 2, 9 ])

    expect(settings(first)[:standalone_pages]).to eq([ 2, 9 ])
    expect(settings(comic("2.cbz", series:))[:standalone_pages]).to eq([])
  end

  it "keeps the choices of a book that joins a series later" do
    book = comic("1.cbz")
    described_class.save_for!(user:, book:, direction: "rtl")
    book.update!(series:)

    expect(settings(book)[:direction]).to eq("rtl")
  end

  it "updates one row per user and series" do
    book = comic("1.cbz", series:)
    described_class.save_for!(user:, book:, direction: "rtl")
    described_class.save_for!(user:, book:, layout: "double")

    expect(user.comic_settings.sole).to have_attributes(series_id: series.id, book_id: nil, direction: "rtl", layout: "double")
  end

  it "refuses unknown values and saves nothing" do
    book = comic("1.cbz", series:)
    [ { direction: "up" }, { layout: "triple" }, { standalone_pages: [ 0 ] }, { standalone_pages: [ "2" ] }, { layout: "double", standalone_pages: (1..501).to_a } ].each do |values|
      expect { described_class.save_for!(user:, book:, **values) }.to raise_error(ActiveRecord::RecordInvalid)
    end
    expect(described_class.count).to eq(0)
  end
end
