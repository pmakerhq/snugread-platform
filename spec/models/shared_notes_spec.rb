require "rails_helper"

# A wrong answer here is a spoiler, or a note its author kept private.
RSpec.describe SharedNotes, :library_roots do
  let(:book) { novel(create(:library)) }
  let(:author) { create(:user, name: "Camille") }
  let(:reader) { create(:user, name: "Ana") }

  def seen(user = reader) = described_class.new(book: book.reload, user:).to_a

  it "gives a note once the reader has read past it, and nothing about it before" do
    note = note_on(author, book, "two", "Delta")
    expect(seen).to eq([])

    read_to(reader, book, "one")
    expect(seen).to eq([])
    read_to(reader, book, "two") # The chapter is still on screen: its CFI does not lead to its text.
    expect(seen).to eq([])

    read_to(reader, book, "three", share: 0.1)
    expect(seen.sole).to have_attributes(id: note.share_token, author: "Camille", text: "Delta", note: "A note on Delta")
  end

  it "follows the reader back when they start the book again" do
    note_on(author, book, "two", "Delta")
    read_to(reader, book, "three")
    expect(seen.size).to eq(1)

    read_to(reader, book, "one")
    expect(seen).to eq([])
  end

  it "gives everything once the book is read" do
    note_on(author, book, "three", "Iota")
    ReadStatus.set(user: reader, book:, status: :read)
    expect(seen.size).to eq(1)
  end

  it "never gives a private highlight or note, nor the reader's own" do
    note_on(author, book, "one", "Alpha", shared: false)
    create(:annotation, user: author, book:, note: nil, locator: { "href" => "OEBPS/one.xhtml", "locations" => { "progression" => 0, "totalProgression" => 0 } })
    note_on(reader, book, "one", "Beta")
    read_to(reader, book, "three")
    expect(seen).to eq([])
  end

  it "stops when the author stops sharing or empties the note, whatever they write there later" do
    note = note_on(author, book, "one", "Alpha")
    read_to(reader, book, "three")

    note.update!(shared: false)
    expect(seen).to eq([])
    note.update!(shared: true)
    expect(seen.size).to eq(1)
    note.update!(note: " ")
    expect(seen).to eq([])
    note.update!(note: "Something else")
    expect(seen).to eq([])
  end

  it "goes with the account of its author" do
    note_on(author, book, "one", "Alpha")
    read_to(reader, book, "three")
    author.update!(disabled_at: Time.current)
    expect(seen).to eq([])
    author.update!(disabled_at: nil)
    expect(seen.size).to eq(1)
    author.destroy!
    expect(seen).to eq([])
  end

  it "gives nothing on a book the library does not show any more" do
    note_on(author, book, "one", "Alpha")
    read_to(reader, book, "three")
    book.update!(removed_at: Time.current)
    expect(seen).to eq([])
  end

  it "does not trust a note that says it is in a chapter read but sits further on" do
    note = note_on(author, book, "one", "Alpha")
    note.update!(locator: note.locator.deep_merge("locations" => { "totalProgression" => 0.95 }))
    read_to(reader, book, "two")
    expect(seen).to eq([])
  end

  it "gives nothing for a note in an unknown part of the book" do
    note = note_on(author, book, "one", "Alpha")
    note.update!(locator: note.locator.merge("href" => "OEBPS/other.xhtml"))
    ReadStatus.set(user: reader, book:, status: :read)
    expect(seen).to eq([])
  end

  it "leaves out what another client added to the place of the note" do
    note = note_on(author, book, "one", "Alpha")
    note.update!(locator: note.locator.merge("device" => "Camille's phone").deep_merge("locations" => { "at" => "2026-12-24" }, "text" => { "before" => "x", "who" => "me" }))
    read_to(reader, book, "three")
    expect(seen.sole.locator.to_json).not_to match(/device|phone|2026|who/)
  end

  it "reads what the reader has read whether or not a note waits, so the time it takes tells nothing" do
    read = Books::ReadText.new(book:, user: reader)
    allow(Books::ReadText).to receive(:new).and_return(read)
    allow(read).to receive(:sections).and_call_original
    seen
    expect(read).to have_received(:sections)
  end
end
