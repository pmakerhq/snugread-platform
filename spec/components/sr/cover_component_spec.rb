require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::CoverComponent, :library_roots, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:book) { create(:book, library: create(:library), title: "Emma") }

  it "falls back to the generated cover on the book's cover-N color" do
    render_inline(described_class.new(book: book))

    expect(page).to have_css(".sr-book__cover[style*='--cover-#{book.id % 6 + 1}']")
    expect(page).to have_css(".sr-book__generated[aria-hidden=true]", text: "Emma")
  end

  it "uses the given alt text on the image" do
    attach_cover(book)

    render_inline(described_class.new(book: book, alt: "Emma", variants: %i[ medium large ], lazy: false))

    expect(page).to have_css("img[alt=Emma]:not([loading])")
    expect(page.find("img")[:srcset]).to match(/ 400w, .* 640w/)
  end
end
