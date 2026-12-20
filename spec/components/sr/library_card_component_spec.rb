require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::LibraryCardComponent, :library_roots, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:library) { create(:library, name: "Novels") }

  def stats(**attrs) = Library::Stats.empty.with(**attrs)

  it "shows the shelf of covers, the counts and one link named by the library" do
    books = [ create(:book, library:, title: "Emma"), create(:book, library:, title: "Persuasion") ]
    attach_cover(books.first)

    render_inline(described_class.new(library:, books:, stats: stats(books: 2, series: 1, authors: 1, bytes: 2048, last_added_at: 2.days.ago)))

    expect(page).to have_link("Novels", href: "/libraries/novels")
    expect(page).to have_link(count: 1)
    expect(page).to have_css(".sr-libcard__shelf img[alt=''][loading=lazy]", count: 1)
    expect(page).to have_css(".sr-book__generated[aria-hidden=true]", text: "Persuasion")
    expect(page).to have_css(".sr-libcard__slot", count: 3)
    expect(page).to have_text("2 books · 1 series · 1 author")
    expect(page).to have_text("2 KB · Last added 2 days ago")
    expect(page).to have_css(".sr-pill", text: "Managed")
  end

  it "shows an empty shelf with the library initial" do
    render_inline(described_class.new(library:))

    expect(page).to have_css(".sr-libcard__slot", count: 5)
    expect(page).to have_css(".sr-libcard__slot[aria-hidden=true]", text: "N")
    expect(page).to have_text("No books yet")
    expect(page).to have_no_css(".sr-libcard__meta")
  end

  it "marks a read-only external library and a running import" do
    external = create(:library, name: "Comics", kind: :external, path: external_root.to_s)

    render_inline(described_class.new(library: external, stats: stats(books: 3, busy: 2)))

    expect(page).to have_css(".sr-pill", text: "External")
    expect(page).to have_css(".sr-pill", text: "Read-only")
    expect(page).to have_css(".sr-pill--info", text: "Importing 2 books")
  end

  it "links admins to books to review and problem files, never members" do
    attention = stats(books: 3, to_review: 4, problems: 1)

    render_inline(described_class.new(library:, stats: attention, admin: true))
    expect(page).to have_link("4 to review", href: "/libraries/novels?review=needs_review")
    expect(page).to have_link("1 problem file", href: "/problem_files?library_id=#{library.id}")

    render_inline(described_class.new(library:, stats: attention))
    expect(page).to have_link(count: 1)
  end
end
