require "rails_helper"

RSpec.describe Audiobooks::ChapterMatch, :library_roots do
  let(:words) { "They walked by the river and talked of the weather. " }
  let(:text) { { "Chapter 1" => [ words * 20 ], "Chapter 2" => [ words * 30 ], "Chapter 3" => [ words * 10 ] } }
  let(:book) { started_book(text) }
  let(:starts) { book.sections.map(&:start_fraction) }

  def audiobook(titles, duration: 60.0)
    build(:audiobook, book:, duration:, chapters: titles.map { |title, start| { "title" => title, "start" => start } })
  end

  def places(...) = described_class.call(audiobook(...))

  it "pairs chapters by their title and leaves out what is only on one side" do
    found = places({ "Opening credits" => 0.0, "Chapter 1" => 5.0, "Chapter 2" => 21.0, "Interview" => 48.0, "Chapter 3" => 50.0 })
    expect(found).to eq([ [ 0.0, 0.0 ], [ 21.0, starts[1].round(6) ], [ 50.0, starts[2].round(6) ], [ 60.0, 1.0 ] ])
  end

  it "reads numbers in digits, letters and Roman numerals" do
    { "Chapter One" => 0.0, "II." => 21.0, "Chapitre trois : La fin" => 50.0 }.then do |titles|
      expect(places(titles).map(&:first)).to eq([ 0.0, 21.0, 50.0, 60.0 ])
    end
  end

  it "falls back on how far chapters without a telling title are" do
    found = places({ "Track 01" => 0.0, "Track 02" => 20.5, "Track 03" => 49.5 })
    expect(found.map(&:first)).to eq([ 0.0, 20.5, 49.5, 60.0 ])
  end

  it "does not pair different names, nor chapters far from each other" do
    expect(places({ "The Storm" => 0.0, "The Harbour" => 30.0 })).to eq([ [ 0.0, 0.0 ], [ 60.0, 1.0 ] ])
    expect(places({ "001" => 0.0, "002" => 58.0 })).to eq([ [ 0.0, 0.0 ], [ 60.0, 1.0 ] ])
  end

  it "takes a number used once as it is, for an audiobook that has only the start of the book" do
    expect(places({ "Chapter 1" => 0.0, "Chapter 2" => 55.0 })).to include([ 55.0, starts[1].round(6) ])
  end

  it "starts at the chapter the audio starts with, not at the title page" do
    audio = { "Chapter 2" => 0.0, "Chapter 3" => 45.0 }
    expect(places(audio).first).to eq([ 0.0, starts[1].round(6) ])
  end

  it "skips the contents when the tracks tell nothing, unless something before chapter 1 is read" do
    text.replace({ "Contents" => [ words * 5 ], **text })
    expect(places({ "Track 01" => 0.0 }).first).to eq([ 0.0, starts[1].round(6) ])
    expect(places({ "Preface" => 0.0, "Chapter 1" => 10.0 }).first(2)).to eq([ [ 0.0, 0.0 ], [ 10.0, starts[1].round(6) ] ])
  end

  it "ends before the notes that follow the last chapter" do
    text["Notes"] = [ words * 20 ]
    last = book.sections.last.start_fraction.round(6)
    expect(places({ "Chapter 1" => 0.0, "Chapter 2" => 20.0, "Chapter 3" => 50.0 }).last).to eq([ 60.0, last ])
  end

  it "finds chapters inside one file" do
    body = "<h2 id='a'>Chapter 1</h2><p>#{words * 10}</p><h2 id='b'>Chapter 2</h2><p>#{words * 30}</p>"
    path = Pathname(book.library.path).join("one.epub")
    build_epub(path, metadata: "<dc:title>One</dc:title>",
      manifest: %(<item id="c" href="c.xhtml" media-type="application/xhtml+xml"/><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/></manifest><spine><itemref idref="c"/></spine><manifest>),
      entries: { "OEBPS/c.xhtml" => "<html><head><title>T</title></head><body>#{body}</body></html>",
                 "OEBPS/nav.xhtml" => %(<html xmlns:epub="x"><body><nav epub:type="toc"><ol><li><a href="c.xhtml#a">Chapter 1</a></li><li><a href="c.xhtml#b">Chapter 2</a></li></ol></nav></body></html>) })
    one = create(:book, library: book.library, relative_path: "one.epub", status: "ready").tap { SearchIndexJob.perform_now(_1.id) }
    found = described_class.call(audiobook({ "Chapter 1" => 0.0, "Chapter 2" => 15.0 }).tap { _1.book = one })
    expect(found[1]).to match([ 15.0, be_within(0.01).of(0.25) ])
  end

  it "knows nothing of a book without text" do
    book.sections.delete_all
    expect(places({ "Chapter 1" => 0.0 })).to eq([])
  end
end
