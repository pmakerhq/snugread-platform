require "rails_helper"

# A wrong answer here is a spoiler. spec/system/read_text_spec.rb checks the same rules on every page of the real reader.
RSpec.describe Books::ReadText, :library_roots do
  let(:library) { create(:library) }
  let(:user) { create(:user) }

  def root = Pathname(library.path)
  def read(book, reader = user) = described_class.new(book: book.reload, user: reader)
  def texts(book) = read(book).sections.map { [ _1.href, _1.text, _1.complete ] }

  def index_book(path, format)
    create(:book, library:, relative_path: Pathname(path).relative_path_from(root).to_s, format:, status: "ready").tap { SearchIndexJob.perform_now(_1.id) }
  end

  # The locator the web reader writes: progression is the top of the page, total the end of it.
  def stop_at(book, href, cfi: nil, top: 0.0, total: nil, **locations)
    row = book.sections.find_by(href:)
    total ||= row.start_fraction + ((row.end_fraction - row.start_fraction) * [ top + 0.1, 1 ].min)
    locator = { "href" => href, "locations" => { "progression" => top, "totalProgression" => total, "cfi" => cfi, **locations.stringify_keys }.compact }
    ReadingProgress.find_or_initialize_by(user:, book:).update!(locator:, percentage: total)
  end

  context "with an EPUB" do
    let(:book) { index_book(write_epub, "epub") }
    let(:whole) { [ [ "OEBPS/one.xhtml", "Alpha\nBeta\nGamma", true ], [ "OEBPS/two.xhtml", "Delta\nEpsilon\nZeta", true ], [ "OEBPS/three.xhtml", "Eta\nTheta\nIota", true ] ] }

    def write_epub(second = %w[ Delta Epsilon Zeta ])
      documents = { "one" => %w[ Alpha Beta Gamma ], "two" => second, "notes" => %w[ Aside ], "three" => %w[ Eta Theta Iota ] }
      items = documents.keys.map { %(<item id="#{_1}" href="#{_1}.xhtml" media-type="application/xhtml+xml"/>) }.join
      spine = documents.keys.map { %(<itemref idref="#{_1}"#{' linear="no"' if _1 == "notes"}/>) }.join
      build_epub(root.join("novel.epub"), metadata: "<dc:title>Novel</dc:title>", manifest: "#{items}</manifest><spine>#{spine}</spine><manifest>",
                 entries: documents.to_h { |name, words| [ "OEBPS/#{name}.xhtml", %(<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{words.map { "<p>#{_1}</p>" }.join}</body></html>) ] })
    end

    it "gives nothing before the first page is opened" do
      expect(read(book).sections).to eq([])
      expect(read(book).text).to eq("")
    end

    it "gives nothing on the first page of the book (0%)" do
      stop_at(book, "OEBPS/one.xhtml", cfi: "epubcfi(/6/2!/4/2,/1:0,/1:5)", total: 0.0)
      expect(texts(book)).to eq([])
    end

    it "stops inside the section being read, at the top of the page on screen" do
      stop_at(book, "OEBPS/two.xhtml", cfi: "epubcfi(/6/4!/4,/4/1:0,/6/1:3)", top: 0.3)

      expect(texts(book)).to eq([ whole[0], [ "OEBPS/two.xhtml", "Delta", false ] ])
      expect(read(book).text).to eq("Alpha\nBeta\nGamma\nDelta")
    end

    it "gives the previous section only on the first page of a section, and not the last page of the one being left" do
      stop_at(book, "OEBPS/two.xhtml", cfi: "epubcfi(/6/4!/4,/2/1:0,/4/1:3)")
      expect(texts(book)).to eq([ whole[0] ])

      stop_at(book, "OEBPS/one.xhtml", cfi: "epubcfi(/6/2!/4,/6/1:0,/6/1:5)", top: 0.9, total: book.sections.first.end_fraction)
      expect(texts(book)).to eq([ [ "OEBPS/one.xhtml", "Alpha\nBeta", false ] ])
    end

    it "gives everything on the last page of the book (100%), and not just before" do
      stop_at(book, "OEBPS/three.xhtml", cfi: "epubcfi(/6/8!/4,/6/1:0,/6/1:4)", top: 0.9, total: 1.0)
      expect(texts(book)).to eq(whole)

      stop_at(book, "OEBPS/three.xhtml", cfi: "epubcfi(/6/8!/4,/6/1:0,/6/1:4)", top: 0.6, total: 0.99)
      expect(texts(book)).to eq([ *whole.first(2), [ "OEBPS/three.xhtml", "Eta\nTheta", false ] ])
    end

    it "leaves the section being read out without a usable place in it" do
      [ nil, "epubcfi(/6/4)", "epubcfi(/6/4!/4/90/1:0)", "epubcfi(/6/4!/4/2/1:900)", "page 12" ].each do |cfi|
        stop_at(book, "OEBPS/two.xhtml", cfi:, top: 0.5)
        expect(texts(book)).to eq([ whole[0] ]), cfi.to_s
      end
    end

    it "gives nothing for notes opened from a link, whose position says 100%" do
      stop_at(book, "OEBPS/notes.xhtml", cfi: "epubcfi(/6/6!/4/2/1:0)", total: 1.0)
      expect(texts(book)).to eq([])
    end

    it "gives everything once marked as read by hand, until reading starts again" do
      ReadStatus.set(user:, book:, status: :read)
      expect(texts(book)).to eq(whole)

      travel 1.minute
      stop_at(book, "OEBPS/one.xhtml", cfi: "epubcfi(/6/2!/4,/4/1:0,/6/1:3)", top: 0.3)
      expect(user.read_statuses.find_by(book:)).to be_read
      expect(texts(book)).to eq([ [ "OEBPS/one.xhtml", "Alpha", false ] ])

      travel 1.minute
      ReadStatus.set(user:, book:, status: :read)
      expect(texts(book)).to eq(whole)

      # Read before the mark, sent after it.
      progress = user.reading_progresses.find_by!(book:)
      travel 1.minute
      ReadingProgress.save_for!(user:, book:, locator: progress.locator, percentage: 0.4, read_at: 90.seconds.ago)
      expect(texts(book)).to eq(whole)
    end

    it "follows a reading started again after a mark that arrives later" do
      book.update!(created_at: 1.day.ago)
      ReadStatus.set(user:, book:, status: :reading, at: 3.hours.ago)
      stop_at(book, "OEBPS/one.xhtml", cfi: "epubcfi(/6/2!/4,/4/1:0,/6/1:3)", top: 0.3)
      ReadStatus.set(user:, book:, status: :read, at: 2.hours.ago)

      expect(user.read_statuses.sole).to be_read
      expect(texts(book)).to eq([ [ "OEBPS/one.xhtml", "Alpha", false ] ])
    end

    it "follows the position when the book became read by itself near the end" do
      stop_at(book, "OEBPS/three.xhtml", top: 0.9, total: 0.985)

      expect(user.read_statuses.find_by(book:)).to be_read.and be_automatic
      expect(texts(book)).to eq(whole.first(2))
    end

    it "gives nothing for a status other than read" do
      ReadStatus.set(user:, book:, status: :reading)
      expect(texts(book)).to eq([])
    end

    it "does not trust a file replaced since the text was stored" do
      book
      write_epub(%w[ Murderer Epsilon Zeta ])
      stop_at(book, "OEBPS/two.xhtml", cfi: "epubcfi(/6/4!/4,/4/1:0,/6/1:3)", top: 0.3)
      expect(texts(book)).to eq([ whole[0] ])

      File.delete(book.absolute_path)
      expect(texts(book)).to eq([ whole[0] ])
    end

    it "gives the earliest place when the section and the share of the book disagree" do
      stop_at(book, "OEBPS/three.xhtml", cfi: "epubcfi(/6/8!/4,/6/1:0,/6/1:4)", top: 0.5, total: 0.1)
      expect(texts(book)).to eq([])

      stop_at(book, "OEBPS/two.xhtml", cfi: "epubcfi(/6/4!/4,/4/1:0,/6/1:3)", top: 0.3, total: 0.95)
      expect(texts(book)).to eq([ whole[0] ])
    end

    it "holds a margin back when only a share of the book is known" do
      first_end = book.sections.first.end_fraction
      { first_end + 0.01 => [], first_end + 0.06 => whole.first(1), 1.0 => whole }.each do |total, expected|
        ReadingProgress.find_or_initialize_by(user:, book:).update!(locator: { "href" => "elsewhere.html", "locations" => { "totalProgression" => total } }, percentage: total)
        expect(texts(book)).to eq(expected), total.to_s
      end
    end

    it "understands the href of a native client, encoded and with a leading slash" do
      stop_at(book, "OEBPS/two.xhtml", top: 0.3)
      progress = user.reading_progresses.first
      progress.update!(locator: progress.locator.merge("href" => "/OEBPS/tw%6F.xhtml#p2"))

      expect(texts(book)).to eq([ whole[0] ])
    end

    it "never uses the position of someone else" do
      stop_at(book, "OEBPS/three.xhtml", total: 1.0, top: 0.9)
      expect(read(book, create(:user)).sections).to eq([])
    end

    it "gives nothing before the book is indexed" do
      stop_at(book, "OEBPS/three.xhtml", total: 1.0, top: 0.9)
      BookSection.where(book:).delete_all
      expect(texts(book)).to eq([])
    end

    # Fixed layout: one page per document, and a CFI that names the document only.
    it "gives the pages before the one on screen in a fixed layout book" do
      row = book.sections.second
      stop_at(book, row.href, cfi: "epubcfi(/6/4)", total: row.end_fraction)
      expect(texts(book)).to eq([ whole[0] ])
    end
  end

  it "gives the pages before the one on screen in a PDF, and all of them on the last" do
    book = index_book(sample_books.pdf(root.join("report.pdf"), title: "Report", pages: 4), "pdf")
    page = ->(number) { { "href" => "publication.pdf", "locations" => { "position" => number, "progression" => (number - 1) / 3.0, "totalProgression" => (number - 1) / 3.0 } } }
    pages = ->(number) do
      ReadingProgress.find_or_initialize_by(user:, book:).update!(locator: page.(number), percentage: (number - 1) / 3.0)
      read(book).sections.map(&:text)
    end

    expect(pages.(1)).to eq([])
    expect(pages.(3)).to eq([ "Report - page 1", "Report - page 2" ])
    expect(pages.(4)).to eq((1..4).map { "Report - page #{_1}" })
  end

  %w[ mobi azw3 ].each do |format|
    it "gives the sections before the one on screen in #{format.upcase}" do
      FileUtils.cp(file_fixture("conversion/alice.#{format}"), root.join("alice.#{format}"))
      book = index_book(root.join("alice.#{format}"), format)
      rows = book.sections.select { _1.characters.positive? }
      stop_at(book, rows[2].href, top: 0.5, cfi: "epubcfi(/6/6!/4/2/1:0)")

      expect(read(book).sections.map(&:href)).to eq(rows.first(2).map(&:href))
      expect(read(book).sections).to all(have_attributes(complete: true))
    end
  end

  it "gives nothing for a comic" do
    book = index_book(sample_books.cbz(root.join("comic.cbz")), "cbz")
    ReadStatus.set(user:, book:, status: :read)
    expect(read(book).sections).to eq([])
  end

  describe ".opening" do
    let(:paragraph) { "It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife. " }

    def opening(chapters, title = "Emma") = described_class.opening(started_book(chapters, title:))

    it "is the first paragraphs, without the title page and the table of contents" do
      section, offset, text = opening({ "Title" => [ "Pride and Prejudice", "by Jane Austen" ], "Contents" => [ "Chapter 1. The secret wedding" ],
                                        "Chapter 1" => [ "Chapter 1", paragraph * 80 ] })

      expect(section).to eq(2)
      expect(text).to start_with("It is a truth").and end_with("of a wife.")
      expect(text.length).to be_between(200, 2_000)
      expect(BookSearchEntry.pick(:body)[offset, text.length]).to eq(text)
    end

    it "is never more than a twentieth of the book, and nothing for a very short one" do
      expect(opening({ "One" => [ paragraph * 50 ] }).last.length).to be <= paragraph.length * 50 / 20
      expect(opening({ "One" => [ paragraph * 10 ] }, "Short")).to be_nil
    end
  end

  it "counts the sections read to their end" do
    book = started_book
    expect(read(book).complete_sections).to eq(0)
    read_until(user, book, 1, 1)
    expect(read(book).complete_sections).to eq(1)
    finish(user, book)
    expect(read(book).complete_sections).to eq(3)
  end
end
