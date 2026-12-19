require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Reader::ToolbarComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:book) { build_stubbed(:book, title: "Emma") }

  it "renders labelled buttons, the title and the extra actions slot" do
    render_inline(described_class.new(book: book)) { "<button>Settings</button>".html_safe }

    expect(page).to have_css("a[aria-label='Back to book'][href='/books/#{book.id}']")
    expect(page).to have_css("button[aria-label='Table of contents'][hidden]", visible: :all)
    expect(page).to have_css("span", text: "Emma")
    expect(page).to have_css("[data-reader-slot='actions'] button", text: "Settings")
  end

  it "falls back to the file name without a title" do
    render_inline(described_class.new(book: build_stubbed(:book, title: nil, relative_path: "dir/emma.epub")))
    expect(page).to have_css("span", text: "emma")
  end
end
