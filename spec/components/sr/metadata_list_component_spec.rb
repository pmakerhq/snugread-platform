require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::MetadataListComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  it "hides entries without a value" do
    render_inline(described_class.new(items: [ [ "Language", "en" ], [ "ISBN", nil ], [ "Publisher", "" ], [ "Path", "a/b.epub", :mono ] ]))

    expect(page).to have_css("dt", text: "Language")
    expect(page).to have_no_css("dt", text: "ISBN")
    expect(page).to have_no_css("dt", text: "Publisher")
    expect(page).to have_css("dd.sr-meta__mono", text: "a/b.epub")
  end

  it "renders nothing when every value is empty" do
    expect(render_inline(described_class.new(items: [ [ "ISBN", nil ] ])).to_html).to be_blank
  end
end
