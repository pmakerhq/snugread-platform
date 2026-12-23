require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Reader::ToolsComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  it "lists the tools it is given, in order, each opening its panel" do
    render_inline(described_class.new) do |tools|
      tools.with_tool(icon: "pencil-square", label: "Notes", panel: "notes_panel")
      tools.with_tool(icon: "bookmark-square", label: "Bookmarks", panel: "bookmarks_panel")
    end

    expect(page).to have_css("button[aria-label='Tools'][data-action='reader-tools#open'][data-reader-tools-panel-param='reader_tools']")
    expect(page.all("dialog#reader_tools li button", visible: :all).map { _1.text.strip }).to eq(%w[ Notes Bookmarks ])
    expect(page).to have_css("li button[aria-haspopup='dialog'][data-action='reader-tools#open'][data-reader-tools-panel-param='notes_panel']", text: "Notes")
  end

  it "closes the sheet before a tool runs its own action, and shows the state of the tool" do
    render_inline(described_class.new) do |tools|
      tools.with_tool(icon: "moon", label: "Sleep timer", data: { action: "reader-sleep#start" }) { "12 min left" }
    end

    expect(page).to have_css("li button[data-action='reader-tools#close reader-sleep#start']:not([aria-haspopup])", text: "12 min left")
  end

  it "repeats a tool in the toolbar on wide screens when asked" do
    render_inline(described_class.new) do |tools|
      tools.with_tool(icon: "magnifying-glass", label: "Search in this book", panel: "search_panel", toolbar: true)
      tools.with_tool(icon: "pencil-square", label: "Notes", panel: "notes_panel")
    end

    expect(page).to have_css("button.sr-icon-btn.max-lg\\:hidden", count: 1)
    expect(page).to have_css("button.max-lg\\:hidden[aria-label='Search in this book'][data-reader-tools-panel-param='search_panel']")
    expect(page).to have_css("li button", text: "Search in this book")
  end

  it "refuses a tool that does nothing" do
    expect { described_class::Tool.new(icon: "moon", label: "Sleep timer") }.to raise_error(ArgumentError)
  end
end
