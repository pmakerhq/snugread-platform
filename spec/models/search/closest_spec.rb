require "rails_helper"

RSpec.describe Search::Closest, :library_roots do
  let(:user) { create(:user) }
  let(:other) { create(:user) }

  def search(query, by = user) = described_class.new(query, user: by)
  def found(...) = search(...).matches.map { [ it.book.title, it.kind ] }

  describe "by meaning" do
    let!(:novel) { started_book(StartedBooks::LONG_NOVEL, description: "Five sisters live in the country.") }

    before do
      use_embeddings
      started_book({ "One" => [ "Nothing much." ] }, title: "Moby Dick", description: "A captain hunts a whale.")
      started_book({ "One" => [ "Nothing much." ] }, title: "The Red House", description: "Who did the murder?")
    end

    it "finds a book by what its description means, in another language too" do
      read_meanings
      match = search("une baleine blanche").matches.first

      expect(match).to have_attributes(book: have_attributes(title: "Moby Dick"), kind: "about", text: "A captain hunts a whale.", section: nil)
      expect(search("une baleine blanche").by).to eq(:meaning)
    end

    it "shows a passage to those who have read it, and to nobody else" do
      finish(other, novel)
      read_until(user, novel, 2)
      read_meanings

      match = search("they got married", other).matches.first
      expect(match).to have_attributes(book: novel, kind: "passage", section: "Chapter 3")
      expect(match.text).to be_present
      expect(found("they got married").to_h[novel.title]).not_to eq("passage")
      expect(found("two dances").first).to eq([ novel.title, "passage" ])
      expect(found("two dances", create(:user)).to_h.values).not_to include("passage")
    end

    it "does not even let the order of the answers tell about unread pages" do
      reader = create(:user)
      read_meanings
      before = found("they got married", reader)
      finish(other, novel)
      read_meanings

      expect(MeaningVector.passage).to exist
      expect(found("they got married", reader)).to eq(before)
    end

    it "takes a passage back when the reader starts the book again" do
      finish(user, novel)
      read_meanings
      expect(found("they got married").first).to eq([ novel.title, "passage" ])

      read_until(user, novel, 0)
      expect(found("they got married").to_h.values).not_to include("passage")
    end

    it "leaves out removed books, and those of another model" do
      read_meanings
      Book.find_by(title: "Moby Dick").update_columns(removed_at: Time.current)
      expect(found("whale").map(&:first)).not_to include("Moby Dick")

      ENV["OLLAMA_EMBED_MODEL"] = "other"
      expect(search("whale").by).to eq(:words)
    end

    it "uses the words while Ollama does not answer" do
      read_meanings
      stub_request(:post, EmbeddingStubs::EMBED_URL).to_timeout

      expect(search("captain hunting a whale")).to have_attributes(by: :words, matches: [ have_attributes(kind: "words") ])
    end
  end

  describe "by the words, without a model" do
    before do
      6.times { started_book({ "One" => [ "A lighthouse keeper." ] }, title: "Filler #{it}", description: "The story of a house.") }
      started_book({ "One" => [ "Nothing." ] }, title: "To the Lighthouse", description: "Two sisters and a painter.")
      started_book({ "One" => [ "Nothing." ] }, title: "Sisters", description: "Two of them and a secret.")
    end

    it "ranks the rare words first, forgives the missing ones and marks those found" do
      search = search("the novel with a lighthouse and two sisters")

      expect(search.by).to eq(:words)
      expect(search.matches.map { it.book.title }).to eq([ "To the Lighthouse", "Sisters" ])
      expect(search.matches.first.text).to include("\u0002")
    end

    it "never tells that the words are in the text of a book" do
      expect(search("a story about a keeper").matches).to eq([])
    end

    it "finds nothing for nothing, and takes any characters" do
      expect(search("").matches).to eq([])
      expect(search("\" OR * NEAR( -- \u0000 '").matches).to eq([])
    end
  end

  it "never reads the notes of readers, shared or not, nor finds a book by them" do
    novel = started_book(StartedBooks::LONG_NOVEL, description: "Five sisters live in the country.")
    [ user, other ].each { finish(it, novel) }
    other.update!(name: "Ada")
    create(:annotation, user: other, book: novel, note: "Zanzibar harpoon", shared: true)
    create(:annotation, user:, book: novel, note: "Zanzibar harpoon")
    expect(search("Zanzibar harpoon").matches).to eq([])

    use_embeddings
    read_meanings
    expect(MeaningVector.passage).to exist
    expect(embedded_texts.join).not_to match(/Zanzibar|harpoon/)
    [ user, other ].each { |reader| expect(search("Zanzibar harpoon", reader).matches.map(&:text).join).not_to match(/Zanzibar|harpoon/) }
  end

  it "takes a sentence for a description, and a few words or a quote for a name" do
    expect(described_class.description?("the novel with a lighthouse")).to be(true)
    expect(described_class.description?("war and peace")).to be(false)
    expect(described_class.description?('"it was the best of times"')).to be(false)
  end
end
