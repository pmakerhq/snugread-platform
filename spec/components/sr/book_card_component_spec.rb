require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::BookCardComponent, :library_roots, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:library) { create(:library) }
  let(:book) { create(:book, library: library, title: "Moby-Dick", status: "ready") }

  it "renders a generated cover when the book has none" do
    render_inline(described_class.new(book: book))

    expect(page).to have_css("a.sr-book[href='/books/#{book.id}']")
    expect(page).to have_css(".sr-book__generated", text: "Moby-Dick")
    expect(page).to have_no_css("img")
    expect(page).to have_css(".sr-book__title", text: "Moby-Dick")
  end

  it "renders a lazy responsive cover image with the first author and series position" do
    attach_cover(book)
    book.book_authors.create!(author: Author.for_name("Herman Melville"), position: 0)
    book.update!(series: Series.create!(name: "Sea"), series_position: 1.5)

    render_inline(described_class.new(book: Book.with_card_data.find(book.id)))

    expect(page).to have_css("img[loading=lazy][srcset][width='2'][height='3'][alt='']")
    expect(page).to have_css(".sr-book__author", text: "Herman Melville")
    expect(page).to have_css(".sr-book__position", text: "1.5")
  end

  it "shows the reading progress as a cover bar and a percentage while reading" do
    user = create(:user)
    read_status = create(:read_status, user:, book:, status: :reading)
    allow(Current).to receive(:user).and_return(user)

    render_inline(described_class.new(book: book, read_status:, percentage: 0.42))

    expect(page).to have_css(".sr-book__bar > span[style='width:42%']")
    expect(page).to have_css(".sr-pill", text: "Reading, 42%")
  end

  it "shows no progress bar once the book is read" do
    user = create(:user)
    read_status = create(:read_status, user:, book:, status: :read)
    allow(Current).to receive(:user).and_return(user)

    render_inline(described_class.new(book: book, read_status:, percentage: 1.0))

    expect(page).to have_no_css(".sr-book__bar")
    expect(page).to have_css(".sr-pill", text: "Read")
  end

  it "shows a Queued pill for pending books and the library when asked" do
    book.update!(status: "pending")

    render_inline(described_class.new(book: book, show_library: true))

    expect(page).to have_css(".sr-pill", text: "Queued")
    expect(page).to have_css(".sr-book__author", text: library.name)
  end
end
