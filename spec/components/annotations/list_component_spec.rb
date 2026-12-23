require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Annotations::ListComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:book) { create(:book, title: "Emma") }

  it "shows the empty state and no export link" do
    render_inline(described_class.new(book: book, annotations: [], panel: true))

    expect(page).to have_text("No highlights yet. Select text to highlight it.")
    expect(page).to have_no_link("Export (Markdown)")
  end

  it "lists entries with chapter, excerpt, note, color word and a hidden not-found badge, escaped" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    annotation = create(:annotation, book: book, color: "pink", note: "<script>x</script> note", text: "an <i>excerpt</i>")
    render_inline(described_class.new(book: book, annotations: [ annotation ], panel: true))

    expect(page).to have_css("li.sr-hl--pink[data-annotation-id='#{annotation.id}']")
    expect(page).to have_text("Pink highlight")
    expect(page).to have_text("Chapter 1")
    expect(page).to have_css("blockquote", text: "an <i>excerpt</i>")
    expect(page).to have_text("<script>x</script> note")
    expect(page).to have_css("a[data-cfi='#{annotation.cfi}'][href$='/reader?highlight=#{annotation.id}']")
    expect(page).to have_css("[data-annotation-missing][hidden]", text: "Location not found in this version of the book", visible: :all)
    expect(page).to have_link("Export (Markdown)", href: "/books/#{book.id}/annotations.md")
    expect(page).to have_button("Delete highlight")
  end

  it "has no delete button outside the reader panel" do
    render_inline(described_class.new(book: book, annotations: [ create(:annotation, book: book) ]))
    expect(page).to have_no_button("Delete highlight")
  end
end
