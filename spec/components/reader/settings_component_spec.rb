require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Reader::SettingsComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:settings) { { font: "serif", font_size: 140, theme: "dark", margins: "wide" } }

  it "renders the current values in labelled groups" do # rubocop:disable RSpec/MultipleExpectations
    render_inline(described_class.new(settings: settings))

    expect(page).to have_css("dialog.sr-sheet[aria-labelledby]")
    expect(page).to have_css("fieldset legend", text: "Theme")
    expect(page).to have_checked_field("Dark", visible: :all)
    expect(page).to have_checked_field("Serif", visible: :all)
    expect(page).to have_checked_field("Wide", visible: :all)
    expect(page).to have_field("Dyslexia friendly", type: "radio", visible: :all)
    expect(page).to have_field("Sepia", type: "radio", visible: :all)
    expect(page).to have_css("output", text: "140%")
    expect(page).to have_css("input[name='reader_settings[font_size]'][value='140']", visible: :all)
    expect(page).to have_css("button[aria-label='Smaller text']")
    expect(page).to have_css("button[aria-label='Larger text']")
    expect(page).to have_css("[role=status][hidden]", text: "Settings not saved", visible: :all)
  end

  it "offers only the theme for PDFs and comics" do
    render_inline(described_class.new(settings: settings, reflowable: false))

    expect(page).to have_css("fieldset legend", text: "Theme")
    expect(page).to have_no_css("legend", text: "Font", visible: :all)
    expect(page).to have_no_css("legend", text: "Text size", visible: :all)
    expect(page).to have_no_css("legend", text: "Margins", visible: :all)
  end

  it "has French strings" do
    I18n.with_locale(:fr) { render_inline(described_class.new(settings: settings)) }

    expect(page).to have_css("legend", text: "Thème")
    expect(page).to have_css("legend", text: "Taille du texte")
  end
end
