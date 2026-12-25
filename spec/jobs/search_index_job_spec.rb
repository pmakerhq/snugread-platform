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
    allow(Books::TextExtractor).to receive(:each_section).and_call_original

    book.update_columns(title: "Renamed Wonder")
    described_class.perform_now(book.id)

    expect(Books::TextExtractor).not_to have_received(:each_section)
    expect(found('"wonder"')).to eq([ book.id ])
    expect(found('"lighthouse"')).to eq([ book.id ])
  end

  it "re-reads the file when it changed since the last indexing" do
    described_class.perform_now(book.id)
    book.update_columns(file_mtime: Time.current + 1.minute)
    allow(Books::TextExtractor).to receive(:each_section).and_call_original

    described_class.perform_now(book.id)

    expect(Books::TextExtractor).to have_received(:each_section).at_least(:once)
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

  describe "sections" do
    def stored(row) = BookSearchEntry.where(rowid: book.id).pick(:body)[row.text_offset, row.characters]

    it "records where each section starts, with its title and its place in the stored text" do
      described_class.perform_now(book.id)
      sections = book.sections.to_a

      expect(sections.map(&:position)).to eq((0...sections.size).to_a)
      expect(sections.first.start_fraction).to eq(0)
      expect(sections.each_cons(2)).to all(satisfy { |a, b| a.end_fraction == b.start_fraction })
      expect(sections.last.end_fraction).to be_within(1e-9).of(1)
      expect(sections.map(&:title)).to include("Chapter 1", "Chapter 3")
      expect(stored(sections.find { _1.title == "Chapter 3" })).to start_with("Chapter 3\nThe Tale, chapter 3").and end_with("whistled a tune.")
    end

    it "keeps them on a metadata change, replaces them with the file and drops them with the book" do
      described_class.perform_now(book.id)
      ids = book.sections.ids
      book.update_columns(title: "Renamed")
      described_class.perform_now(book.id)
      expect(book.sections.reload.ids).to eq(ids)

      sample_books.epub(path, title: "The Tale", author: "Ann Writer", chapters: 5)
      book.update_columns(file_mtime: 1.minute.from_now)
      described_class.perform_now(book.id)
      expect(book.sections.reload.where("title LIKE 'Chapter%'").count).to eq(5)

      book.update_columns(removed_at: Time.current)
      described_class.perform_now(book.id)
      expect(book.sections.reload).to be_empty
    end

    it "never points past the text that is kept" do
      stub_const("SearchIndexJob::MAX_BODY_CHARS", 50)
      described_class.perform_now(book.id)

      expect(book.sections.sum(&:characters)).to be <= 50
      expect(book.sections.last.characters).to eq(0)
    end

    it "reads again, once, the books indexed before sections existed" do
      described_class.perform_now(book.id)
      comic = create(:book, library:, status: "ready", format: "cbz", search_indexed_at: Time.current)
      expect { described_class.fill_sections }.not_to have_enqueued_job(described_class)

      BookSection.delete_all
      expect { described_class.fill_sections }.to have_enqueued_job(described_class).with(book.id).exactly(:once)
      expect(book.reload.search_indexed_at).to be_nil
      expect(comic.reload.search_indexed_at).to be_present
      expect(found('"lighthouse"')).to eq([ book.id ])
    end
  end

  it "ignores unknown books" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  describe "triggers" do
    it "keeps one waiting job per book, but adds one while another runs" do
      other = create(:book, library:, status: "ready")
      job = solid_queue_job(described_class.new(book.id))
      expect { book.update!(title: "Other") }.not_to have_enqueued_job(described_class)
      expect { other.update!(title: "Another") }.to have_enqueued_job(described_class).with(other.id)

      job.ready_execution.destroy!
      expect { book.update!(title: "Third") }.to have_enqueued_job(described_class).with(book.id)
    end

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
