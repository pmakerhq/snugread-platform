require "rails_helper"

RSpec.describe Search::Passages, :library_roots do
  let(:user) { create(:user) }

  def locators(book, query, whole: true) = described_class.new(book, Search::Query.new(query).to_fts, user:, whole:).locators

  def indexed(body, format: "epub", href: "c0.xhtml", text_offset: 0)
    create(:book, format:, status: "ready").tap do |book|
      BookSearchEntry.replace(book.id, { "title" => "T" }, body:)
      BookSection.replace(book.id, [ { position: 0, href:, title: nil, size: 1, text_offset:, characters: body.length - text_offset } ])
    end
  end

  it "takes the places with the most words of the query, in reading order" do
    filler = "nothing here. " * 40
    book = indexed("a whale. #{filler}the captain and his whale. #{filler}whale. #{filler}another whale.")

    places = locators(book, "captain whale").map { it.dig(:text, :before).last(8) + it.dig(:text, :highlight) }
    expect(places).to eq([ "a whale", "re. the captain", "g here. whale" ])
  end

  it "counts characters, not bytes, and finds words without their accents" do
    text = locators(indexed("Élégie « déjà » à l’œuvre : le café était fermé."), "cafe").sole[:text]
    expect(text).to eq(before: "Élégie « déjà » à l’œuvre : le ", highlight: "café", after: " était fermé.")
  end

  it "is not misled by control characters in the text of a book" do
    text = locators(indexed("odd \u0002 text \u0003 and a whale here"), "whale").sole[:text]
    expect(text).to eq(before: "odd \u0002 text \u0003 and a ", highlight: "whale", after: " here")
  end

  it "opens a PDF at its page" do
    expect(locators(indexed("a whale", format: "pdf", href: "page=1"), "whale").sole).to include(href: "publication.pdf", locations: a_hash_including(position: 1, fragments: [ "page=1" ]))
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
