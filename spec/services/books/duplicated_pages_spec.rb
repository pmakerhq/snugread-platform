require "rails_helper"

RSpec.describe Books::DuplicatedPages, :library_roots do
  let(:library) { create(:library) }
  let(:series) { Series.create!(name: "Cycle") }

  # Each volume: 8 distinct story pages with the shared credits page (seed 99) at `credits_at`.
  def volume(index, credits_at: 9)
    name = "v#{index}.cbz"
    pages = (1..8).map { textured_page((index * 100) + _1) }.insert(credits_at - 1, textured_page(99))
    entries = pages.each_with_index.to_h { |bytes, i| [ format("p%02d.png", i + 1), bytes ] }
    build_cbz(Pathname(library.path).join(name), entries:)
    create(:book, library:, relative_path: name, format: "cbz", status: "ready", series:).tap { ComicPageHashJob.perform_now(_1.id) }
  end

  it "flags a page at the end of 3 volumes as recurring in each" do
    books = Array.new(3) { volume(_1) }

    flags = described_class.call(books)

    expect(flags.keys).to match_array(books.map(&:id))
    expect(flags.values).to all(eq([ described_class::Flag.new(9, false, 3) ]))
  end

  it "reports nothing for a series with fewer than 3 volumes" do
    expect(described_class.call(Array.new(2) { volume(_1) })).to be_empty
  end

  it "reports nothing when the shared page is in the middle of the volume" do
    books = Array.new(3) { volume(_1, credits_at: 5) }
    expect(described_class.call(books)).to be_empty
  end

  it "stops counting a removed volume" do
    books = Array.new(3) { volume(_1) }
    books.last.update!(removed_at: Time.current)
    expect(described_class.call(books)).to be_empty
  end

  it "only reports repeats for a comic without series" do
    book = create(:book, library:, relative_path: "solo.cbz", format: "cbz", status: "ready")
    book.comic_pages.create!(position: 1, entry_name: "a", sha256: "a" * 64, dhash: "1" * 16)
    book.comic_pages.create!(position: 2, entry_name: "b", sha256: "b" * 64, dhash: "1" * 16, repeated_in_book: true)
    expect(described_class.call([ book ])).to eq(book.id => [ described_class::Flag.new(2, true, nil) ])
  end
end
