require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe BookLengthComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  def render_book(locale: :en, **attrs)
    I18n.with_locale(locale) { render_inline(described_class.new(book: build(:book, **attrs))) }
  end

  it "shows estimated pages and reading time in English" do
    render_book(word_count: 80_000, estimated_reading_minutes: 320)

    expect(page).to have_text("about 320 pages · 5 hr 20 min")
    expect(page).to have_css("span[aria-label='Estimated reading time: 5 hours 20 minutes']")
  end

  it "shows real pages and French durations" do
    render_book(locale: :fr, format: "pdf", page_count: 200, estimated_reading_minutes: 45)

    expect(page).to have_text("200 pages · 45 min")
    expect(page).to have_css("span[aria-label='Temps de lecture estimé : 45 minutes']")
  end

  it "formats hours in French" do
    render_book(locale: :fr, word_count: 80_000, estimated_reading_minutes: 320)

    expect(page).to have_text("environ 320 pages · 5 h 20 min")
  end

  it "uses the small body size from the type scale on cards" do
    render_book(estimated_reading_minutes: 45)

    expect(page).to have_css("span.text-body-sm.text-ink-muted", text: "45 min")
    expect(page).to have_no_css(".text-sm")
  end

  it "inherits the surrounding size when not small" do
    render_inline(described_class.new(book: build(:book, estimated_reading_minutes: 45), small: false))

    expect(page).to have_no_css(".text-body-sm")
  end

  it "renders nothing when empty" do
    expect(render_book.to_html).to be_blank
  end
end
