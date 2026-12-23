require "rails_helper"

RSpec.describe LibraryScanJob, :library_roots do
  let(:library) { create(:library) }
  let(:dir) { Pathname(library.path) }

  def scan(lib = library) = described_class.perform_now(lib)
  def add_epub(name, title: name, **) = sample_books.epub(dir.join("#{name}.epub"), title:, author: "Ada").tap { |p| settle(p) }
  def book(name) = library.books.find_by!(relative_path: "#{name}.epub")

  before { ActiveJob::Base.queue_adapter.enqueued_jobs.clear }

  it "creates one pending book per supported file and enqueues its analysis" do
    add_epub("one")
    settle(sample_books.pdf(dir.join("sub/two.pdf"), title: "Two"), sample_books.cbz(dir.join("c.cbz")))
    dir.join("notes.txt").write("not a book")

    expect { scan }.to change(Book, :count).by(3).and have_enqueued_job(BookAnalysisJob).exactly(3).times

    expect(library.books.order(:relative_path).pluck(:relative_path, :format, :status, :title)).to eq(
      [ [ "c.cbz", "cbz", "pending", "c" ], [ "one.epub", "epub", "pending", "one" ], [ "sub/two.pdf", "pdf", "pending", "two" ] ]
    )
    expect(book("one").checksum).to eq(Digest::SHA256.file(dir.join("one.epub")).hexdigest)
    expect(library.reload.last_scanned_at).to be_present
  end

  it "refreshes open admin pages when a scan finishes" do
    allow(library).to receive(:broadcast_refresh_later)
    scan
    expect(library).to have_received(:broadcast_refresh_later)
  end

  it "writes nothing when rescanning unchanged files" do
    add_epub("one")
    scan
    before = library.books.pluck(:id, :updated_at)
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear

    writes = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)/i) && !payload[:sql].include?("libraries")
    end
    scan
    ActiveSupport::Notifications.unsubscribe(subscriber)

    expect(writes).to be_empty
    expect(library.books.pluck(:id, :updated_at)).to eq(before)
    expect(ActiveJob::Base.queue_adapter.enqueued_jobs.map { |job| job[:job] }).to eq([ LiveUpdatesJob, Turbo::Streams::BroadcastStreamJob ])
  end

  it "re-analyzes a modified file and only touches size and mtime when content is unchanged" do
    path = add_epub("one")
    scan
    book("one").ready!
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear

    settle(path, age: 2.hours)
    expect { scan }.not_to have_enqueued_job(BookAnalysisJob)
    expect(book("one")).to be_ready

    sample_books.epub(path, title: "Changed", author: "Ada")
    settle(path)
    expect { scan }.to have_enqueued_job(BookAnalysisJob).once
    expect(book("one")).to be_pending
  end

  it "keeps the same book when a file moves or is renamed within the library" do
    path = add_epub("one")
    scan
    id = book("one").id

    FileUtils.mkdir_p(dir.join("moved"))
    FileUtils.mv(path, dir.join("moved/renamed.epub"))
    expect { scan }.not_to change(Book, :count)

    expect(Book.find(id)).to have_attributes(relative_path: "moved/renamed.epub", status: "pending", removed_at: nil)
  end

  it "keeps the same book when a file moves to another library" do
    other = create(:library)
    path = add_epub("one")
    scan
    id = book("one").id

    FileUtils.mv(path, File.join(other.path, "one.epub"))
    scan(other)
    scan

    expect(Book.count).to eq(1)
    expect(Book.find(id)).to have_attributes(library_id: other.id, relative_path: "one.epub")
  end

  it "does not steal the identity of a book that is still there when a file is copied" do
    path = add_epub("one")
    scan
    FileUtils.cp(path, dir.join("copy.epub"))
    settle(dir.join("copy.epub"))

    scan

    expect(library.books.pluck(:relative_path)).to contain_exactly("one.epub", "copy.epub")
    expect(library.books.missing).to be_empty
  end

  it "marks deleted files missing, never destroys them, and restores them" do
    path = add_epub("one")
    add_epub("two")
    scan
    path.delete

    scan
    expect(book("one")).to have_attributes(status: "missing", removed_at: be_present)
    expect(book("two")).not_to be_missing

    sample_books.epub(path, title: "one", author: "Ada")
    settle(path)
    scan
    expect(book("one")).to have_attributes(status: "pending", removed_at: nil)
  end

  it "records unreadable, empty and unrecognized files as failed" do
    unreadable = add_epub("locked")
    dir.join("empty.pdf").write("")
    dir.join("fake.epub").write("nope")
    settle(dir.join("empty.pdf"), dir.join("fake.epub"))
    File.chmod(0o000, unreadable)

    expect { scan }.to have_enqueued_job(BookAnalysisJob).exactly(0).times
    File.chmod(0o644, unreadable)

    expect(library.books.failed.pluck(:relative_path)).to contain_exactly("locked.epub", "empty.pdf", "fake.epub")
    expect(library.books.find_by(relative_path: "empty.pdf").error_message).to eq("The file is empty.")
    expect(library.books.find_by(relative_path: "fake.epub").error_message).to include("not a supported book format")
  end

  it "does not mark everything missing when the folder is suddenly empty" do
    path = add_epub("one")
    scan
    path.delete

    allow(Rails.logger).to receive(:warn)
    scan

    expect(book("one")).not_to be_missing
    expect(Rails.logger).to have_received(:warn).with(/unavailable/)
  end

  it "ignores dotfiles, hidden folders, NAS folders, partial downloads and outside symlinks" do
    %w[ .hidden.epub .Trash/a.epub @eaDir/b.epub #recycle/c.epub ].each do |name|
      sample_books.epub(dir.join(name), title: "x", author: "y")
      settle(dir.join(name))
    end
    FileUtils.cp(add_epub("real"), dir.join("book.epub.part"))
    outside = sample_books.epub(roots_dir.join("outside.epub"), title: "o", author: "o")
    settle(outside)
    File.symlink(outside, dir.join("link.epub"))
    File.symlink(dir.join("real.epub"), dir.join("inside-link.epub"))

    scan

    expect(library.books.pluck(:relative_path)).to contain_exactly("real.epub", "inside-link.epub")
  end

  it "skips a file still being copied and schedules another pass" do
    sample_books.epub(dir.join("fresh.epub"), title: "f", author: "a")

    expect { scan }.to have_enqueued_job(described_class).with(library)
    expect(Book.count).to eq(0)
  end

  it "does not mark a settling known file missing" do
    path = add_epub("one")
    scan
    FileUtils.touch(path)

    scan

    expect(book("one")).not_to be_missing
  end

  it "stores unicode names exactly as the filesystem returns them" do
    name = "Cr\u00E8me br\u00FBl\u00E9e"
    add_epub(name)
    scan
    expect(library.books.pluck(:relative_path)).to eq([ "#{name}.epub" ])
  end

  it "aborts without changes when the folder is missing" do
    add_epub("one")
    scan
    FileUtils.rm_rf(dir)

    expect { scan }.to raise_error(described_class::UnreadableLibrary)
    expect(book("one")).not_to be_missing
  end

  it "scans a library right after it is created" do
    expect { create(:library) }.to have_enqueued_job(described_class)
  end

  describe "a book left pending" do
    before do
      add_epub("one")
      scan
      book("one").update_columns(updated_at: 2.hours.ago)
      ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    end

    it "is analyzed again when its analysis is gone" do
      expect { scan }.to have_enqueued_job(BookAnalysisJob).with(book("one")).once
    end

    it "is analyzed again when its analysis gave up, replacing the failed job" do
      failed = solid_queue_job(BookAnalysisJob.new(book("one")), :failed)

      expect { scan }.to have_enqueued_job(BookAnalysisJob).with(book("one")).once
      expect(SolidQueue::Job.exists?(failed.id)).to be(false)
    end

    it "is left alone while its analysis waits or runs" do
      %i[ ready running ].each do |state|
        job = solid_queue_job(BookAnalysisJob.new(book("one")), state)
        expect { scan }.not_to have_enqueued_job(BookAnalysisJob)
        job.destroy!
      end
    end

    it "is left alone when its file is not there" do
      dir.join("one.epub").delete
      expect { scan }.not_to have_enqueued_job(BookAnalysisJob)
    end
  end

  it "indexes the generated sample library" do
    paths = sample_books.populate(dir)
    settle(paths)

    scan

    expect(library.books.count).to eq(paths.size)
    expect(library.books.failed.pluck(:relative_path)).to eq([ "Broken/Corrupt Book.epub" ])
    expect(library.books.group(:format).count).to include("epub" => 33, "pdf" => 3, "cbz" => 2, "cbr" => 1, "mobi" => 1)
  end
end
