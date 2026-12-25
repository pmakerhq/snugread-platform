require "rails_helper"

RSpec.describe Search::Passages, :library_roots do
  let(:user) { create(:user) }

  def locators(book, query, whole: true) = described_class.new(book, Search::Query.new(query), user:, whole:).locators

  # A book with these sections, stored one after the other as SearchIndexJob does.
  def indexed(*texts, format: "epub", href: "c%d.xhtml")
    create(:book, format:, status: "ready").tap do |book|
      BookSearchEntry.replace(book.id, { "title" => "T" }, body: texts.map { "#{it}\n" }.join)
      offset = 0
      BookSection.replace(book.id, texts.each_with_index.map do |text, position|
        { position:, href: href % position, title: nil, size: 1, text_offset: offset, characters: text.length }.tap { offset += text.length + 1 }
      end)
    end
  end

  def highlights(book, query, **) = locators(book, query, **).map { [ it[:href], it.dig(:text, :highlight) ] }

  it "takes the places with all the words of the query first, in reading order" do
    filler = "nothing here. " * 1_000
    book = indexed("a whale. #{filler}whale. #{filler}more whale. #{filler}the captain and his whale. #{filler}another whale.")

    places = locators(book, "captain whale").map { it.dig(:text, :before).last(8) + it.dig(:text, :highlight) }
    expect(places).to eq([ "a whale", "g here. whale", "re. the captain" ])
  end

  it "keeps apart the words at the end of a section and at the beginning of the next one" do
    expect(highlights(indexed("He saw the whale", "Whale songs were heard"), "whale")).to eq([ [ "c0.xhtml", "whale" ], [ "c1.xhtml", "Whale" ] ])
    expect(highlights(indexed("He met the queen", "Alice walked on"), "queen alice")).to eq([ [ "c0.xhtml", "queen" ], [ "c1.xhtml", "Alice" ] ])
  end

  it "finds words and phrases wherever the text is cut", :aggregate_failures do
    [ -20, -10, -5, 0, 5 ].map { described_class::PIECE + it }.each do |length|
      text = "#{("é " * length).first(length)} the lighthouse keeper whistled #{"b " * 4_000}"
      place = locators(indexed(text), '"lighthouse keeper whistled"').sole
      expect(place[:text]).to include(before: a_string_ending_with(" the "), highlight: "lighthouse keeper whistled"), length.to_s
      expect(place.dig(:locations, :progression)).to eq(text.index("lighthouse").fdiv(text.length))
    end
  end

  it "keeps the matches of a piece when all the words are together only after its end" do
    start = "a whale. "
    text = "#{start}#{("b " * described_class::PIECE).first(described_class::PIECE - start.length - 1)}c captain whale."
    expect(text.index(" captain")).to eq(described_class::PIECE)

    places = locators(indexed(text), "captain whale").map { [ it.dig(:locations, :progression), it.dig(:text, :highlight) ] }
    expect(places).to eq([ [ 2.fdiv(text.length), "whale" ], [ text.index("captain").fdiv(text.length), "captain whale" ] ])
  end

  it "cuts words as the search index does" do
    expect(ActiveRecord::Base.connection.select_value("SELECT sql FROM sqlite_master WHERE name = 'book_search_entries'")).to include("tokenize='#{BookSearchEntry::TOKENIZER}'")
  end

  it "counts characters, not bytes, and finds words without their accents" do
    text = locators(indexed("Élégie « déjà » à l’œuvre : le café était fermé."), "cafe").sole[:text]
    expect(text).to eq(before: "Élégie « déjà » à l’œuvre : le ", highlight: "café", after: " était fermé.")
  end

  it "is not misled by control characters in the text of a book" do
    text = locators(indexed("odd \u0002 text \u0003 and a whale here"), "whale").sole[:text]
    expect(text).to eq(before: "odd \u0002 text \u0003 and a ", highlight: "whale", after: " here")
  end

  it "is not misled by the characters that mark the matches in the text of a book" do
    text = locators(indexed("odd \u{FDD0} text \u{FDD1} and a whale\u{FDD0} here \u{FDD1}"), "whale").sole[:text]
    expect(text).to eq(before: "odd \u{FDD0} text \u{FDD1} and a ", highlight: "whale", after: "\u{FDD0} here \u{FDD1}")
  end

  it "opens a PDF at its page" do
    expect(locators(indexed("a whale", format: "pdf", href: "page=%d"), "whale").sole).to include(href: "publication.pdf", locations: a_hash_including(position: 1, fragments: [ "page=1" ]))
  end

  it "shows no word past the position, not even around a match" do
    book = started_book
    read_until(user, book, 1, 1)
    after = locators(book, "danced", whole: false).sole.dig(:text, :after)
    expect(after).to end_with("come there again.").or end_with("come there again.\n")
  end

  it "gives nothing for a book without sections, or when only its details match" do
    book = indexed("a whale")
    expect(locators(book, "T")).to be_empty
    book.sections.delete_all
    expect(locators(book, "whale")).to be_empty
  end
end
