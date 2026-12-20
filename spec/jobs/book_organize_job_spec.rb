require "rails_helper"

RSpec.describe BookOrganizeJob, :library_roots do
  let(:library) { create(:library) }

  let!(:book) { add_book(library: library, title: "Emma", published_on: Date.new(1815, 1, 1)) }
  let(:target) { "Unknown Author/Emma (1815)/Emma - Unknown Author.epub" }

  def add_book(library:, path: "inbox/file.epub", **attrs)
    full = Pathname(library.path).join(path)
    full.dirname.mkpath
    full.write(attrs.delete(:content) || "content #{SecureRandom.hex(4)}")
    create(:book, library: library, relative_path: path, **attrs)
  end

  it "moves the file, updates the record and removes emptied directories" do
    described_class.perform_now(book)

    expect(book.reload.relative_path).to eq(target)
    expect(File.file?(book.absolute_path)).to be true
    expect(Pathname(library.path).join("inbox")).not_to exist
    expect(Pathname(library.path)).to exist
  end

  it "never moves a failed book: its metadata was never read" do
    book.update!(status: :failed, error_message: Book::PDF_MALFORMED)

    described_class.perform_now(book)
    expect(book.reload.relative_path).to eq("inbox/file.epub")
  end

  it "is idempotent" do
    described_class.perform_now(book)
    expect { described_class.perform_now(book.reload) }.not_to(change { book.reload.updated_at })
  end

  it "suffixes a taken target and never overwrites it" do
    existing = add_book(library: library, path: target, title: "Other")
    original = File.read(existing.absolute_path)

    described_class.perform_now(book)

    expect(book.reload.relative_path).to eq(target.sub(".epub", " (2).epub"))
    expect(File.read(existing.absolute_path)).to eq(original)
    expect { described_class.perform_now(book) }.not_to(change { book.reload.relative_path })
  end

  it "does not touch an untracked file at the target" do
    full = Pathname(library.path).join(target)
    full.dirname.mkpath
    full.write("precious")

    described_class.perform_now(book)

    expect(full.read).to eq("precious")
    expect(book.reload.relative_path).to end_with("(2).epub")
  end

  it "skips missing books and books without a title" do
    book.update_columns(status: "missing")
    described_class.perform_now(book)
    untitled = add_book(library: library, path: "x/untitled.epub")
    described_class.perform_now(untitled)

    expect([ book.reload.relative_path, untitled.reload.relative_path ]).to eq([ "inbox/file.epub", "x/untitled.epub" ])
  end

  it "never touches a read-only external library" do
    external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
    ro_book = add_book(library: external, title: "Emma")

    described_class.perform_now(ro_book)

    expect(ro_book.reload.relative_path).to eq("inbox/file.epub")
  end

  it "moves a book of a writable external library" do
    external = create(:library, kind: :external, writable: true, path: external_root.join("rw").tap(&:mkpath).to_s)
    rw_book = add_book(library: external, title: "Emma")

    described_class.perform_now(rw_book)

    expect(rw_book.reload.relative_path).to eq("Unknown Author/Emma/Emma - Unknown Author.epub")
  end

  it "moves the file back when the database update fails" do
    allow(book).to receive(:update!).and_raise(ActiveRecord::RecordInvalid)

    expect { described_class.perform_now(book) }.to raise_error(ActiveRecord::RecordInvalid)

    expect(File.file?(book.absolute_path)).to be true
    expect(Pathname(library.path).join(target)).not_to exist
  end

  it "skips a target whose path another record already holds" do
    create(:book, library: library, relative_path: target, status: "missing")
    described_class.perform_now(book)

    expect(book.reload.relative_path).to end_with("(2).epub")
  end

  it "refuses a target that escapes the library through a symlink" do
    outside = Pathname(Dir.mktmpdir("outside")).realpath
    Pathname(library.path).join("Unknown Author").make_symlink(outside)

    expect { described_class.perform_now(book) }.to raise_error(described_class::UnsafePath)
    expect(outside.children).to be_empty
  ensure
    FileUtils.rm_rf(outside)
  end

  it "discards the job when the source file is gone" do
    File.delete(book.absolute_path)
    expect { described_class.perform_now(book) }.not_to raise_error
  end

  describe "triggers" do
    include ActiveJob::TestHelper

    it "enqueues on title change in a managed library" do
      expect { book.update!(title: "Persuasion") }.to have_enqueued_job(described_class).with(book)
    end

    it "does not enqueue on unrelated changes" do
      expect { book.update!(language: "en") }.not_to have_enqueued_job(described_class)
    end

    it "enqueues after analysis of a managed book when enrichment is off or already done" do
      stub_const("Extractors::Epub", double(call: Extractors::Result.new(title: "Extracted")))
      stub_const("ENV", ENV.to_hash.merge("SNUGREAD_AUTO_ENRICH" => "false"))
      expect { BookAnalysisJob.perform_now(book) }.to have_enqueued_job(described_class)
    end

    it "waits for enrichment instead, which organizes once done, found or not" do
      stub_const("Extractors::Epub", double(call: Extractors::Result.new(title: "Extracted")))
      expect { BookAnalysisJob.perform_now(book) }.not_to have_enqueued_job(described_class)
      expect(book.reload.activity).to eq("enriching")

      allow(Enrichment::Run).to receive(:call).and_return(0)
      expect { MetadataEnrichmentJob.perform_now(book.id) }.to have_enqueued_job(described_class).with(book)
      expect(book.reload.activity).to be_nil

      book.update!(enriched_at: Time.current)
      expect { BookAnalysisJob.perform_now(book) }.to have_enqueued_job(described_class)
    end

    it "does not reorganize an external writable library on analysis, only on a later edit" do
      external = create(:library, kind: :external, writable: true, path: external_root.join("rw").tap(&:mkpath).to_s)
      ext_book = add_book(library: external, title: "Emma")
      stub_const("Extractors::Epub", double(call: Extractors::Result.new(title: "Extracted")))

      expect { BookAnalysisJob.perform_now(ext_book) }.not_to have_enqueued_job(described_class)
      expect { ext_book.reload.update!(title: "Edited") }.to have_enqueued_job(described_class)
    end

    it "never enqueues for a read-only external library" do
      external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      ro_book = add_book(library: external, title: "Emma")

      expect { ro_book.update!(title: "Edited") }.not_to have_enqueued_job(described_class)
    end
  end
end
