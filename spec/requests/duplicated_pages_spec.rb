require "rails_helper"

RSpec.describe "Duplicated pages reports", :library_roots do
  let(:user) { create(:user) }
  let(:series) { Series.create!(name: "Cycle") }
  let(:books) { Array.new(3) { |i| create(:book, library: create(:library), relative_path: "v#{i}.cbz", format: "cbz", status: "ready", series:, title: "Volume #{i}") } }

  before do
    sign_in_as(user)
    books.each { _1.comic_pages.create!(position: 1, entry_name: "1.png", sha256: "a" * 64, dhash: "ab" * 8) }
  end

  it "shows the flagged pages of a book" do
    get duplicated_pages_book_path(books.first)
    expect(response.body).to include("Page 1").and include("Appears in 3 volumes of this series")
  end

  it "shows one line per volume on the series page" do
    get duplicated_pages_series_path(series)
    expect(response.body).to include("Volume 1").and include("1 duplicated page")
  end

  it "is empty without flags" do
    ComicPage.delete_all
    get duplicated_pages_book_path(books.first)
    expect(response.body).not_to include("Duplicated pages")
  end
end
