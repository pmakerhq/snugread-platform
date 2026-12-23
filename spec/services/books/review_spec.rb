require "rails_helper"

RSpec.describe Books::Review, :library_roots do
  let(:book) do
    create(:book, title: "Ariol", language: "fr", series: Series.create!(name: "Ariol"), series_position: 1).tap do |book|
      book.book_authors.create!(author: Author.for_name("Emmanuel Guibert"), position: 0)
    end
  end
  let(:same) { { "title" => " ARIOL", "authors" => [ "Emmanuel Guibert" ], "series" => "ariol", "series_position" => "1", "language" => "fr", "confidence" => "high" } }

  it "finds no change in the same values, whatever the case and spacing" do
    expect(described_class.changes?(book, same)).to be(false)
    expect(described_class.changes?(book, "title" => "Ariol")).to be(false)
  end

  it "sees a different value and a blank one the AI fills" do
    [ { "title" => "Ariol 2" }, { "authors" => [ "Marc Boutavant" ] }, { "series_position" => "2" }, { "language" => "en" },
      { "publisher" => "BD kids" }, { "isbn" => "9782747044622" } ].each do |change|
      expect(described_class.changes?(book, same.merge(change))).to be(true), change.inspect
    end
  end

  describe ".clear_useless" do
    it "drops the waiting reviews that change nothing, but not the values the AI set on its own" do
      changed = create(:book, title: "Emma", status: "ready", ai_suggestion: { "title" => "Emma, revised" })
      filled = create(:book, title: "Dune", status: "ready", ai_suggestion: { "title" => "Dune" }, metadata_sources: { "title" => "ai" })
      book.update!(status: "ready", ai_suggestion: same)

      described_class.clear_useless

      expect(Book.awaiting_review).to contain_exactly(changed, filled)
      expect(BookVerificationJob).to have_been_enqueued.with(book)
    end
  end
end
