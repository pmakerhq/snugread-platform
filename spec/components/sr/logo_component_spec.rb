require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::LogoComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers
  it "renders the lockup with theme roles instead of fixed colors" do
    render_inline(described_class.new)

    svg = page.find("svg.sr-logo")
    expect(svg["role"]).to eq("img")
    expect(svg["aria-label"]).to eq("SnugRead")
    expect(rendered_content).to include('fill="var(--accent)"', 'fill="var(--ink)"')
    expect(rendered_content).not_to include("#C2331A")
  end

  it "hides the mark from assistive technology when decorative" do
    render_inline(described_class.new(variant: :mark, decorative: true))

    expect(page.find("svg.sr-logo", visible: :all)["aria-hidden"]).to eq("true")
  end
end
