require "rails_helper"

RSpec.describe Books::Characters, :library_roots do
  let(:user) { create(:user) }
  let(:book) { started_book }

  def characters(of: book) = described_class.new(book: of.reload, user:)
  def texts(name, **) = characters(**).passages(name).map(&:text)

  it "names nobody before the book was opened" do
    expect(characters.names).to eq([])
    expect(texts("Mr. Darcy")).to eq([])
  end

  it "stops at the position, and follows it when the user goes back" do
    read_until(user, book, 1, 2)
    expect(characters.names.map(&:label)).to include("Mr. Bennet")
    expect(characters.names.map(&:label).join).not_to match(StartedBooks::SPOILERS)
    expect(texts("Mr. Darcy")).to eq([ "Mr. Darcy danced only once with Mrs. Hurst. Everybody hoped that he would never come there again." ])
    expect(texts("Wickham")).to eq([])

    read_until(user, book, 1)
    expect(texts("Mr. Darcy")).to eq([])
  end

  it "gives the passages of the whole book once finished, first appearance first" do
    finish(user, book)
    passages = characters.passages("Darcy")
    expect(passages.map(&:section).uniq).to eq([ "Chapter 2", "Chapter 3" ])
    expect(passages.last.text).to match(/Elizabeth married Mr. Darcy/)
  end

  it "takes a selection for the person, and any other word for itself" do
    finish(user, book)
    expect(characters.find("Elizabeth’s,").label).to eq("Elizabeth")
    expect(characters.find("gentlemen")).to have_attributes(label: "gentlemen", listed: false)
    expect(characters.find("…")).to be_nil
    expect(characters.find("a" * 81)).to be_nil
  end

  it "marks the name in a passage" do
    finish(user, book)
    expect(described_class.mark("Then Mr. Darcy left.", characters.find("Mr. Darcy"))).to eq([ [ "Then ", false ], [ "Mr. Darcy", true ], [ " left.", false ] ])
  end

  it "starts with the earlier volumes, once finished" do
    series = Series.for_name("The Bennets", sort_name: "Bennets")
    first = started_book({ "One" => [ "Then Gandolin met Mr. Darcy. He liked Gandolin at once." ] }, title: "Volume one", series:, series_position: 1)
    second = started_book(title: "Volume two", series:, series_position: 2)
    read_until(user, second, 1, 1)
    expect(characters(of: second).passages("Mr. Darcy").map(&:book)).to eq([ second ])

    finish(user, first)
    expect(characters(of: second).passages("Mr. Darcy").map(&:book)).to eq([ first, second ])
    expect(characters(of: second).earlier_names.map(&:label)).to eq([ "Gandolin" ])
  end
end
