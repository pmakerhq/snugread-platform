require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Reader::AnnotationPopoverComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  it "puts the colors first, then the note, then the actions of the block" do
    render_inline(described_class.new) do
      vc_test_controller.view_context.render(Reader::SelectionActionComponent.new(icon: "share", label: "Share quote", data: { controller: "quote" }))
    end

    expect(page).to have_css(".sr-hl-popover__bar .sr-hl-swatch", count: 4)
    expect(page.all(".sr-hl-popover__bar ~ .sr-hl-popover__actions .sr-hl-action").map { _1.text.strip }).to eq([ "Add note", "Share quote" ])
    expect(page).to have_css("button[type='button'].sr-hl-action[data-controller='quote']")
  end
end
