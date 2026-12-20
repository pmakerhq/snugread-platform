require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::EmptyStateComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  it "renders the art disc, a heading, the text and the action" do
    render_inline(described_class.new(title: "Your library is empty", text: "Upload a few books.", art: :search, class: "mt-8")) { "<a href='/uploads'>Upload books</a>".html_safe }

    expect(page).to have_css(".sr-empty.mt-8 > .sr-empty__art[aria-hidden=true] > svg.sr-icon")
    expect(page).to have_css("h2.sr-empty__title", text: "Your library is empty")
    expect(page).to have_css("p.sr-empty__text", text: "Upload a few books.")
    expect(page).to have_link("Upload books")
  end

  it "defaults to the book stack art and honors the heading level" do
    render_inline(described_class.new(title: "Nothing", heading: :h1))

    expect(page).to have_css(".sr-empty__art svg")
    expect(page).to have_css("h1.sr-empty__title", text: "Nothing")
    expect(page).to have_no_css("p.sr-empty__text")
  end

  it "drops the art when inline" do
    render_inline(described_class.new(title: "Nothing", size: :inline))

    expect(page).to have_no_css(".sr-empty__art")
  end

  it "rejects unknown art" do
    expect { described_class.new(title: "Nothing", art: :mascot) }.to raise_error(ArgumentError)
  end
end
