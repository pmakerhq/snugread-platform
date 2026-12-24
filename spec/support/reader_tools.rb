# Opens a panel through the Tools sheet of the web reader.
module ReaderToolsHelpers
  def open_tool(name)
    click_button "Tools"
    within("#reader_tools") { click_button name }
    expect(page).to have_css("dialog[open]", count: 1)
    expect(page).to have_no_css("#reader_tools[open]")
  end
end

RSpec.configure { |config| config.include ReaderToolsHelpers, type: :system }
