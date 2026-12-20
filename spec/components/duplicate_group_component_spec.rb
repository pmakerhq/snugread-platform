require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe DuplicateGroupComponent, :library_roots, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:library) { create(:library) }
  let(:series) { Series.create!(name: "Highbury") }
  let!(:first) do
    create(:book, library: library, title: "Emma", relative_path: "emma-one.epub", file_size: 1_000,
                  language: "en", publisher: "Murray", published_on: Date.new(1815, 12, 23), series: series, series_position: 1)
  end
  let!(:second) do
    create(:book, library: library, title: "Emma", relative_path: "emma-two.pdf", format: "pdf", file_size: 2_000_000,
                  language: "en", publisher: "Penguin", published_on: Date.new(1815, 12, 23), series: series, series_position: 1)
  end
  let(:group) { DuplicateGroup.create!(kind: :same_book, match_key: "emma") }

  before do
    austen = Author.create!(name: "Jane Austen")
    [ first, second ].each { |book| book.book_authors.create!(author: austen, position: 0) }
    first.update_column(:duplicate_key, "emma")
    second.update_column(:duplicate_key, "emma")
    allow(group).to receive(:books).and_return(Book.where(id: [ first.id, second.id ]))
  end

  # The first card's value for a field; both cards carry the same rows.
  def row(field) = page.first("dt", text: field, exact_text: true).find(:xpath, "following-sibling::dd")

  it "marks the fields that differ between members with an icon and a word" do
    render_inline(described_class.new(group: group))

    %w[ Publisher Format Size ].each do |field|
      expect(row(field)).to have_css(".sr-pill", text: "Differs")
    end
    expect(page).to have_css(".sr-pill", text: "Differs", count: 6)
    expect(page).to have_css(".sr-pill svg[aria-hidden='true']", count: 6)
  end

  it "leaves identical fields unmarked" do
    render_inline(described_class.new(group: group))

    %w[ Series Language Year ].each { |field| expect(row(field)).to have_no_text("Differs") }
    expect(page).to have_css("h3", text: "Emma").and have_no_css("h3 .sr-pill")
    expect(page).to have_text("Highbury, book 1").and have_text("Jane Austen")
  end

  it "marks a cover present on one member only" do
    attach_cover(first)

    render_inline(described_class.new(group: group))

    expect(page).to have_text("Has a cover").and have_text("No cover")
    expect(row("Cover")).to have_text("Differs")
  end

  it "marks a field set on one member as differing and shows Not set on the other" do
    second.update!(publisher: nil)

    render_inline(described_class.new(group: group))

    expect(page).to have_text("Not set")
    expect(page).to have_css("dd", text: /Not set\s*Differs/)
  end

  it "says it in French" do
    I18n.with_locale(:fr) { render_inline(described_class.new(group: group)) }

    expect(page).to have_css(".sr-pill", text: "Diffère", count: 6).and have_css("dt", text: "Éditeur")
  end
end
