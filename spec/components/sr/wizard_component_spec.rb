require "rails_helper"

RSpec.describe Sr::WizardComponent, type: :component do
  include ViewComponent::TestHelpers

  subject(:html) do
    render_inline(described_class.new(steps: %w[ welcome admin_account done ], current: "admin_account", scope: "setup", form: "f", back_path: "/back")) { "BODY" }
    page
  end

  it "marks the current step, the done ones and writes the position" do
    expect(html).to have_css("li.sr-step[aria-current='step']", text: "Admin account")
    expect(html).to have_css("li.sr-step--done", text: "Welcome")
    expect(html).to have_text("Step 2 of 3")
    expect(html).to have_text("BODY")
  end

  it "renders back and a next button bound to the form" do
    expect(html).to have_link("Back", href: "/back")
    expect(html).to have_css("button[type=submit][form=f]", text: "Continue")
  end
end
