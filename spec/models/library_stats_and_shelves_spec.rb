require "rails_helper"

RSpec.describe Library, ".stats and .shelves", :library_roots do
  it "counts browsable books, series, authors and busy, review and problem books per library" do
    library = create(:library)
    series = Series.create!(name: "Rougon")
    author = Author.for_name("Zola")
    ready = create(:book, library:, status: "ready", series:, file_size: 100, metadata_sources: { "title" => "open_library", "authors" => "open_library" })
    ready.book_authors.create!(author:, position: 0)
    create(:book, library:, status: "pending", file_size: 50)
    create(:book, library:, status: "failed")
    create(:book, library:, removed_at: Time.current)

    stats = described_class.stats[library.id]

    expect(stats).to have_attributes(books: 2, series: 1, authors: 1, bytes: 150, busy: 1, to_review: 1, problems: 1)
    expect(stats.last_added_at).to be_within(1.second).of(Time.current)
    expect(described_class.stats[0]).to eq(Library::Stats.empty)
  end

  it "puts at most five books on a shelf, those with a cover first" do
    library = create(:library)
    books = Array.new(7) { |i| create(:book, library:, title: "B#{i}", created_at: i.days.ago) }
    attach_cover(books.last)

    shelf = described_class.shelves[library.id]

    expect(shelf.map(&:id)).to eq([ books.last, *books.first(4) ].map(&:id))
    expect(described_class.shelves[0]).to eq([])
  end
end
