require "rails_helper"

RSpec.describe HighlightSearch do
  let(:user) { create(:user) }
  let(:emma) { create(:book, title: "Emma", sort_title: "emma", status: "ready") }
  let(:persuasion) { create(:book, title: "Persuasion", sort_title: "persuasion", status: "ready") }

  def highlight(text, book: emma, at: 0.2, user: self.user, **attributes)
    create(:annotation, user:, book:, text:, locator: build(:annotation).locator.deep_merge("locations" => { "totalProgression" => at }), **attributes)
  end

  def found(query) = described_class.new(user, query:).relation.map(&:text)

  it "finds the words of the text and of the note, in any order, without accents, the last one by its beginning" do
    highlight("L'été déjà fini, la mer grondait", note: "À relire en décembre")
    highlight("La mer calme")

    expect(found("ete mer")).to eq([ "L'été déjà fini, la mer grondait" ])
    expect(found("DÉCEMBRE grondait")).to eq([ "L'été déjà fini, la mer grondait" ])
    expect(found("l’été")).to eq([ "L'été déjà fini, la mer grondait" ])
    expect(found("mer gron")).to eq([ "L'été déjà fini, la mer grondait" ])
    expect(found('"mer calme"')).to eq([ "La mer calme" ])
    expect(found("mer orage")).to eq([])
  end

  it "takes any input as words" do
    highlight("the sea")
    [ "\"", "sea OR", "NOT sea", "text:sea", "(((", "*", "sea AND (", "a" * 500, "\u0000" ].each { |query| expect { found(query) }.not_to raise_error }
    expect(found("?!")).to eq([])
  end

  it "never finds another user's highlight" do
    highlight("the sea", user: create(:user))
    expect(found("sea")).to eq([])
    expect(found("")).to eq([])
    expect(described_class.new(user).books).to eq([])
  end

  it "follows the text and the note" do
    annotation = highlight("the sea", note: "storm")
    annotation.update!(note: "calm")
    expect([ found("storm"), found("calm") ]).to eq([ [], [ "the sea" ] ])
    annotation.update!(note: nil)
    expect(found("calm")).to eq([])
    annotation.destroy!
    expect(AnnotationSearchEntry.count).to eq(0)
  end

  it "groups by book, the last highlighted first, in reading order" do
    highlight("late in Emma", at: 0.9, created_at: 3.days.ago)
    highlight("in Persuasion", book: persuasion, created_at: 2.days.ago)
    highlight("early in Emma", at: 0.1, created_at: 1.day.ago)
    expect(found("")).to eq([ "early in Emma", "late in Emma", "in Persuasion" ])
    expect(described_class.new(user, book_id: persuasion.id.to_s).relation.map(&:text)).to eq([ "in Persuasion" ])
  end

  it "exports by title, so that a new highlight does not move the others" do
    highlight("in Persuasion", book: persuasion, created_at: 1.hour.ago)
    highlight("in Emma", created_at: 2.hours.ago)
    expect(described_class.new(user).by_title.map(&:text)).to eq([ "in Emma", "in Persuasion" ])
  end

  it "keeps the highlights of books that cannot be opened any more" do
    emma.update!(removed_at: Time.current, status: "missing")
    highlight("the sea")
    expect(found("sea")).to eq([ "the sea" ])
    expect(described_class.new(user).books).to eq([ emma ])
  end

  it "marks the words found in the text and the note" do
    annotation = highlight("the sea", note: "sea again")
    text, note = described_class.new(user, query: "sea").marked([ annotation ])[annotation.id]
    expect(BookSearchEntry.highlight(text)).to eq("the <mark>sea</mark>")
    expect(BookSearchEntry.highlight(note)).to eq("<mark>sea</mark> again")
  end
end
