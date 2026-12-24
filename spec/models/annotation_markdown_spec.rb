require "rails_helper"

RSpec.describe AnnotationMarkdown do
  let(:book) { create(:book, title: "Emma #1", status: "ready") }

  def highlight(text, chapter: "Chapter 1", **attributes)
    create(:annotation, book:, text:, locator: build(:annotation).locator.merge("title" => chapter), **attributes)
  end

  def export(*annotations) = described_class.new(annotations:).to_s

  it "quotes every paragraph and drops the indentation of the source" do
    expect(export(highlight("One line\n      wrapped.\r\n\r\n    Second paragraph."))).to include("> One line\n> wrapped.\n>\n> Second paragraph.\n")
  end

  it "escapes what means something in Markdown, in the text, the note and the titles", :aggregate_failures do
    markdown = export(highlight("# A\n===\n1. *b* _c_ `d`\n- [e](f) <i>&amp; $x^2$ | ~~g~~ \\", note: "> h\n---", chapter: "*II*\n# x"))
    expect(markdown).to include("# Emma \\#1", "## \\*II\\* \\# x")
    expect(markdown).to include("> \\# A\n> \\===\n> 1\\. \\*b\\* \\_c\\_ \\`d\\`\n> \\- \\[e\\](f) \\<i\\>\\&amp; \\$x\\^2\\$ \\| \\~\\~g\\~\\~ \\\\")
    expect(markdown).to include("Note: \\> h  \n\\---")
  end

  it "leaves ordinary prose alone" do
    expect(export(highlight("Well-read, 3.5 times (at least)! In 1815."))).to include("> Well-read, 3.5 times (at least)! In 1815.\n")
  end

  it "names each chapter once and starts a new title for each book" do
    other = create(:annotation, text: "elsewhere", book: create(:book, title: "Persuasion"))
    markdown = export(highlight("one"), highlight("two"), highlight("three", chapter: "Chapter 2"), other)
    expect(markdown.scan(/^#.*/)).to eq([ "# Emma \\#1", "## Chapter 1", "## Chapter 2", "# Persuasion", "## Chapter 1" ])
  end
end
