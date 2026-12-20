require "rails_helper"

RSpec.describe ComicPageHashJob, :library_roots do
  let(:library) { create(:library) }

  def comic(name, entries, format: "cbz", series: nil)
    path = Pathname(library.path).join(name)
    format == "cbz" ? build_cbz(path, entries:) : build_cbr(path, entries:)
    create(:book, library:, relative_path: name, format:, status: "ready", series:)
  end

  def pages(*seeds) = seeds.each_with_index.to_h { |seed, i| [ format("p%02d.png", i + 1), seed.is_a?(String) ? seed : textured_page(seed) ] }

  it "flags a credits page repeated later in the same archive" do
    entries = pages(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 2)
    book = comic("a.cbz", entries)

    described_class.perform_now(book.id)

    rows = book.comic_pages.to_a
    expect(rows.size).to eq(20)
    expect(rows.select(&:repeated_in_book).map(&:position)).to eq([ 20 ])
    expect(rows.first).to have_attributes(entry_name: "p01.png", sha256: match(/\A\h{64}\z/), dhash: match(/\A\h{16}\z/))
  end

  it "never flags blank pages" do
    book = comic("b.cbz", pages(1, blank_page(255), 3, blank_page(255), blank_page(0)))

    described_class.perform_now(book.id)

    expect(book.comic_pages.pluck(:uniform)).to eq([ false, true, false, true, true ])
    expect(book.comic_pages.where(repeated_in_book: true)).to be_empty
  end

  it "skips non-image entries and keeps natural order" do
    entries = { "ComicInfo.xml" => comic_info("<Title>X</Title>"), "notes.txt" => "hi", "Thumbs.db" => "x", "page10.png" => textured_page(10), "page2.png" => textured_page(2) }
    book = comic("c.cbz", entries)

    described_class.perform_now(book.id)

    expect(book.comic_pages.pluck(:entry_name)).to eq(%w[ page2.png page10.png ])
  end

  it "skips a corrupt entry and keeps archive positions" do
    book = comic("d.cbz", pages(1, "garbage", 3))

    described_class.perform_now(book.id)

    expect(book.comic_pages.pluck(:position)).to eq([ 1, 3 ])
  end

  it "skips an entry the archive cannot read (oversized, corrupt) and keeps the others" do
    book = comic("f.cbz", pages(1, 2, 3))
    archive = Extractors::ComicArchive.for(book.absolute_path)
    allow(Extractors::ComicArchive).to receive(:for).and_return(archive)
    allow(archive).to receive(:read_page).and_wrap_original do |original, name|
      name == "p02.png" ? raise(Extractors::UnreadableFile.new(:entry_too_large, name:)) : original.call(name)
    end

    described_class.perform_now(book.id)

    expect(book.comic_pages.pluck(:position)).to eq([ 1, 3 ])
  end

  it "is idempotent and replaces rows" do
    book = comic("e.cbz", pages(1, 2))

    2.times { described_class.perform_now(book.id) }
    expect(book.comic_pages.count).to eq(2)

    build_cbz(book.absolute_path, entries: pages(1, 2, 3))
    described_class.perform_now(book.id)
    expect(book.comic_pages.count).to eq(3)
  end

  it "hashes CBR archives" do
    book = comic("f.cbr", pages(1, 2, 1), format: "cbr")

    described_class.perform_now(book.id)

    expect(book.comic_pages.pluck(:repeated_in_book)).to eq([ false, false, true ])
  end

  it "leaves the archive untouched" do
    book = comic("g.cbz", pages(1, 2))
    before = Digest::SHA256.file(book.absolute_path).hexdigest

    described_class.perform_now(book.id)

    expect(Digest::SHA256.file(book.absolute_path).hexdigest).to eq(before)
  end

  it "ignores non comic books and discards unknown ids" do
    epub = create(:book, library:)
    expect { described_class.perform_now(epub.id) }.not_to change(ComicPage, :count)
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  it "is enqueued by the analysis of a comic" do
    book = comic("h.cbz", pages(1, 2))
    expect { BookAnalysisJob.perform_now(book) }.to have_enqueued_job(described_class).with(book.id)
  end

  describe "a file organized elsewhere" do
    include ActiveJob::TestHelper

    let(:book) { comic("i.cbz", pages(1, 2)).tap { _1.update!(title: "Le coq sportif") } }

    def organize! = BookOrganizeJob.perform_now(book)

    it "hashes the file at the path the book has when the job runs" do
      described_class.perform_later(book.id)
      organize!
      expect(book.reload.relative_path).not_to eq("i.cbz")

      perform_enqueued_jobs(only: described_class)

      expect(book.comic_pages.count).to eq(2)
    end

    it "hashes again at the new path when the file moves while it is read, and never fails" do
      allow(Extractors::ComicArchive).to receive(:for).and_wrap_original do |original, path|
        organize! if path.end_with?("i.cbz")
        original.call(path)
      end

      expect { described_class.perform_now(book.id) }.to have_enqueued_job(described_class).with(book.id)
      perform_enqueued_jobs(only: described_class)

      expect(book.comic_pages.count).to eq(2)
    end

    it "skips a file that vanished" do
      allow(Extractors::ComicArchive).to receive(:for).and_wrap_original { |original, path| File.delete(path) && original.call(path) }
      allow(Rails.logger).to receive(:warn)

      expect { described_class.perform_now(book.id) }.not_to have_enqueued_job(described_class)
      expect(Rails.logger).to have_received(:warn).with(/skipped/)
    end
  end
end
