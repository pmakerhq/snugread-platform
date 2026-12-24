require "rails_helper"

RSpec.describe Audiobook, :library_roots do
  let(:book) { started_book(title: "Pride and Prejudice") }
  let(:library) { book.library }

  it "suggests the audiobooks that share the title, the right author first" do
    book.authors = [ Author.create!(name: "Jane Austen") ]
    create(:audiobook, library:, title: "Pride & Prejudice, dramatised", author: "A Cast")
    create(:audiobook, library:, title: nil, author: nil, relative_path: "Old/Pride and Prejudice.m4b")
    create(:audiobook, library:, title: "Pride and Prejudice (Unabridged)", author: "J. Austen")
    create(:audiobook, library:, title: "Emma")
    create(:audiobook, library:, title: "Pride and Prejudice", status: :missing)

    expect(described_class.likely_for(book).map(&:name)).to eq([ "Pride and Prejudice (Unabridged)", "Pride and Prejudice", "Pride & Prejudice, dramatised" ])
  end

  it "keeps only the places that agree with the sentences found" do
    audiobook = create(:audiobook, library:, places: [ [ 0.0, 0.0 ], [ 10.0, 0.5 ], [ 40.0, 0.8 ] ])
    audiobook.attach!(book)
    audiobook.update!(places: [ [ 0.0, 0.0 ], [ 10.0, 0.5 ], [ 40.0, 0.8 ] ])
    AudiobookAlignment.create!(audiobook:, book:, status: :done, sentences: [ [ 5.0, 0.1, 0.11 ], [ 20.0, 0.3, 0.31 ] ])
    expect(audiobook.reload.agreed_places).to eq([ [ 0.0, 0.0 ], [ 40.0, 0.8 ] ])
  end

  it "belongs to one book with flowing text" do
    comic = create(:book, library:, format: "cbz", relative_path: "a.cbz")
    expect(build(:audiobook, library:, book: comic)).not_to be_valid
  end
end
