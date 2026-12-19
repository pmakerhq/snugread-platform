require "rails_helper"

RSpec.describe SearchIndexJob, :library_roots do
  let(:library) { create(:library) }
  let(:path) { sample_books.epub(Pathname(library.path).join("tale.epub"), title: "The Tale", author: "Ann Writer", text: "Meanwhile the lighthouse keeper whistled a tune.") }
  let(:book) { create(:book, library: library, status: "ready", title: "The Tale", relative_path: "tale.epub", file_mtime: 1.day.ago).tap { path } }

  def found(expression) = BookSearchEntry.matching(Book.all, expression).pluck(:id)

  it "makes a phrase from inside the book findable" do
    described_class.perform_now(book.id)

    expect(found('"lighthouse keeper whistled"')).to eq([ book.id ])
    expect(book.reload.search_indexed_at).to be_present
  end

  it "indexes title, authors, series, description and subjects" do
    book.update!(description: "<p>A story of <b>salt</b>.</p>", series: Series.for_name("Harbour Cycle", sort_name: "Harbour Cycle"))
    book.authors << Author.for_name("Ann Writer", sort_name: "Writer, Ann")
    book.tags << Tag.for_name("Seafaring")
    described_class.perform_now(book.id)

    %w[ Tale writer harbour salt seafaring ].each { |word| expect(found(%("#{word}"))).to eq([ book.id ]), word }
  end

  it "reindexes metadata without reading the file" do
    described_class.perform_now(book.id)
    allow(Books::TextExtractor).to receive(:each_chunk).and_call_original

    book.update_columns(title: "Renamed Wonder")
    described_class.perform_now(book.id)

    expect(Books::TextExtractor).not_to have_received(:each_chunk)
    expect(found('"wonder"')).to eq([ book.id ])
    expect(found('"lighthouse"')).to eq([ book.id ])
  end

  it "re-reads the file when it changed since the last indexing" do
    described_class.perform_now(book.id)
    book.update_columns(file_mtime: Time.current + 1.minute)
    allow(Books::TextExtractor).to receive(:each_chunk).and_call_original

    described_class.perform_now(book.id)

    expect(Books::TextExtractor).to have_received(:each_chunk)
  end

  it "keeps a single row per book on repeated runs" do
    2.times { described_class.perform_now(book.id) }
    expect(BookSearchEntry.where(rowid: book.id).count).to eq(1)
  end

  it "deletes the row when the book is removed, missing or destroyed" do
    described_class.perform_now(book.id)
    book.update_columns(removed_at: Time.current)
    described_class.perform_now(book.id)
    expect(BookSearchEntry.indexed?(book.id)).to be(false)
    expect(book.reload.search_indexed_at).to be_nil

    book.update_columns(removed_at: nil)
    described_class.perform_now(book.id)
    expect(BookSearchEntry.indexed?(book.id)).to be(true)

    book.destroy!
    expect(BookSearchEntry.indexed?(book.id)).to be(false)
  end

  it "indexes metadata only when the file is missing" do
    book.update_columns(relative_path: "nowhere.epub")
    described_class.perform_now(book.id)

    expect(found('"tale"')).to eq([ book.id ])
  end

  it "caps the body" do
    stub_const("SearchIndexJob::MAX_BODY_CHARS", 50)
    described_class.perform_now(book.id)

    expect(found('"lighthouse"')).to be_empty
    expect(found('"tale"')).to eq([ book.id ])
  end

  it "ignores unknown books" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  describe "triggers" do
    it "enqueues after an analysis, a title change and a restore, but not after unrelated changes" do
      book
      expect { book.update!(analyzed_at: Time.current) }.to have_enqueued_job(described_class).with(book.id)
      expect { book.update!(title: "Other") }.to have_enqueued_job(described_class)
      expect { book.update!(removed_at: Time.current) }.to have_enqueued_job(described_class)
      expect { book.update!(language: "fr") }.not_to have_enqueued_job(described_class)
    end

    it "is enqueued by assign_metadata outside an analysis only" do
      result = Extractors::Result.new(title: "Fresh")
      expect { book.assign_metadata(result, source: "user") }.to have_enqueued_job(described_class).at_least(:once)
      book.analyzing = true
      expect { book.assign_metadata(Extractors::Result.new(title: "Fresher"), source: "user") }.to have_enqueued_job(described_class).exactly(:once) # the title column callback
    end
  end

  describe "snugread:search:rebuild" do
    it "clears the index and enqueues every browsable book" do
      Rails.application.load_tasks
      described_class.perform_now(book.id)
      other = create(:book, library: library, status: "failed")
      BookSearchEntry.replace(other.id, { "title" => "stale" })

      expect { Rake::Task["snugread:search:rebuild"].execute }.to output(/Reindexing 1 books/).to_stdout
        .and have_enqueued_job(described_class).with(book.id).exactly(:once)
      expect(BookSearchEntry.count).to eq(0)
      expect(book.reload.search_indexed_at).to be_nil
    end
  end
end
