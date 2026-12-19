require "rails_helper"

RSpec.describe Books::DuplicateKey do
  it "ignores accents, case and punctuation" do
    expect(described_class.call(title: "L'Étranger !", author: "albert camus")).to eq("letranger|albert camus|")
  end

  it "includes the series position without a trailing .0" do
    expect(described_class.call(title: "Volume", author: "a b", series_position: BigDecimal("2"))).to eq("volume|a b|2")
    expect(described_class.call(title: "Volume", author: "a b", series_position: BigDecimal("2.5"))).to eq("volume|a b|2.5")
  end

  it "builds a key without author" do
    expect(described_class.call(title: "Dracula")).to eq("dracula||")
  end

  it "gives no key for short or blank titles" do
    expect(described_class.call(title: "A")).to be_nil
    expect(described_class.call(title: "1!")).to be_nil
    expect(described_class.call(title: nil)).to be_nil
  end

  it "uses the first author by position" do
    book = create(:book, title: "Good Omens")
    book.book_authors.create!(author: Author.for_name("Terry Pratchett"), position: 1)
    book.book_authors.create!(author: Author.for_name("Neil Gaiman"), position: 0)

    expect(described_class.for(book.reload)).to eq("good omens|neil gaiman|")
  end
end
