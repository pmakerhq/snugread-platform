require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe DuplicatedPagesComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:flags) { [ Books::DuplicatedPages::Flag.new(20, true, nil), Books::DuplicatedPages::Flag.new(7, false, 3) ] }

  def render_flags(flags, locale: :en) = I18n.with_locale(locale) { render_inline(described_class.new(flags:)) }

  it "lists page numbers with their reason in English" do
    render_flags(flags)
    expect(page).to have_css("h2", text: "Duplicated pages")
    expect(page).to have_css("li", text: "Page 20 · Repeated in this book")
    expect(page).to have_css("li", text: "Page 7 · Appears in 3 volumes of this series")
  end

  it "renders in French" do
    render_flags(flags, locale: :fr)
    expect(page).to have_css("li", text: "Page 20 · Répétée dans ce livre")
    expect(page).to have_css("li", text: "Page 7 · Présente dans 3 tomes de cette série")
  end

  it "renders nothing when no page is flagged" do
    expect(render_flags([]).to_html).to be_blank
  end
end
