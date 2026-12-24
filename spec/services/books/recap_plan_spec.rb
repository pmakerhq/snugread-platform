require "rails_helper"

RSpec.describe Books::RecapPlan do
  def section(title, words, complete: true, text: nil)
    Books::ReadText::Section.new(position: 0, href: "#{title}.xhtml", title:, text: text || ("#{title || "It"} rains. " * words), complete:)
  end

  def plan(*sections) = described_class.new(sections)

  it "cuts chapters into steps that end with a sentence and leave nothing out" do
    long = section("Two", 2_600)
    chapters = plan(section("One", 200), long).chapters

    expect(chapters.map { [ _1.title, _1.steps.size ] }).to eq([ [ "One", 1 ], [ "Two", 3 ] ])
    expect(chapters.last.steps.map(&:text).join).to eq(long.text)
    expect(chapters.last.steps.map(&:text)).to all(match(/\.\s*\z/)).and all(satisfy { _1.length <= described_class::STEP + described_class::SHORT })
  end

  it "puts a title page with the chapter after it, and a section without a title with the chapter before it" do
    chapters = plan(section("Dedication", 5), section("One", 200), section(nil, 200), section("Two", 200)).chapters
    expect(chapters.map { [ _1.title, _1.href ] }).to eq([ [ "One", "One.xhtml" ], [ "Two", "Two.xhtml" ] ])
  end

  it "cuts a book without titles, such as a PDF, by length" do
    expect(plan(*Array.new(30) { section(nil, 200) }).chapters.map { _1.steps.size }).to eq([ 1, 1, 1, 1, 1, 1 ])
  end

  it "gives a step the same digest whatever is read after it, and another one when any text before it changes" do
    one, two = section("One", 200), section("Two", 200)
    expect(plan(one, two).steps.first).to eq(plan(one).steps.first)
    expect(plan(one, two).steps.last.digest).not_to eq(plan(one.with(text: "#{one.text}!"), two).steps.last.digest)
  end

  it "knows which steps hold text of the section being read, and waits until there is enough of it" do
    steps = plan(section("One", 200), section("Two", 1_900, complete: false)).steps
    expect(steps.map(&:complete)).to eq([ true, false, false ])
    expect(plan(section("One", 200), section("Two", 20, complete: false)).chapters.map { _1.steps.size }).to eq([ 1, 0 ])
  end
end
