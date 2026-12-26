require "rails_helper"

RSpec.describe BulkOperationJob, :backup_root, :library_roots do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :admin) }
  let(:library) { create(:library, name: "Managed") }
  let!(:emma) { add_book(title: "Emma") }
  let!(:persuasion) { add_book(title: "Persuasion") }

  def add_book(title:, library: self.library, path: nil, **attrs)
    path ||= "inbox/#{title.parameterize}.epub"
    full = Pathname(library.path).join(path)
    full.dirname.mkpath
    full.write("content of #{title}")
    create(:book, library: library, relative_path: path, title: title, sort_title: title.downcase, status: "ready", **attrs)
  end

  def run(action, books, user: admin, **params)
    operation = user.bulk_operations.create!(action: action, params: params.transform_keys(&:to_s), book_ids: Array(books).map(&:id))
    described_class.perform_now(operation)
    operation.reload
  end

  it "sets the series and locks it, optionally numbering in the selected order" do
    operation = run("set_series", [ persuasion, emma ], series_name: "Austen", number: "1")

    expect(operation).to be_completed
    expect(operation.succeeded_count).to eq(2)
    expect(persuasion.reload.series.name).to eq("Austen")
    expect([ persuasion.series_position, emma.reload.series_position ]).to eq([ 1, 2 ])
    expect(emma.locked_fields).to include("series")
    expect(emma.metadata_sources["series"]).to eq("user")
    expect(operation.finished_at).to be_present
  end

  it "clears the series when the name is empty" do
    emma.update!(series: Series.create!(name: "Old"), series_position: 1)

    run("set_series", emma, series_name: "")

    expect(emma.reload.series).to be_nil
    expect(emma.series_position).to be_nil
  end

  it "replaces and adds authors" do
    run("set_authors", [ emma, persuasion ], authors: "Jane Austen; Anne Other")
    expect(emma.reload.authors.map(&:name)).to eq([ "Jane Austen", "Anne Other" ])

    run("add_author", [ emma, persuasion ], authors: "Jane Austen; Third Person")
    expect(emma.reload.authors.map(&:name)).to eq([ "Jane Austen", "Anne Other", "Third Person" ])
  end

  it "sets and clears the language" do
    run("set_language", [ emma, persuasion ], language: "fr")
    expect(emma.reload.language).to eq("fr")
    expect(emma.locked_fields).to include("language")

    run("set_language", emma, language: "")
    expect(emma.reload.language).to be_nil
    expect(emma.locked_fields).to include("language")
  end

  it "adds and removes tags" do
    run("add_tags", [ emma, persuasion ], tags: "romance, classic")
    expect(emma.reload.tags.map(&:name)).to contain_exactly("romance", "classic")

    run("remove_tags", emma, tags: "Classic")
    expect(emma.reload.tags.map(&:name)).to eq([ "romance" ])
    expect(persuasion.reload.tags.size).to eq(2)
  end

  it "leaves the other tags whole when one contains a comma" do
    emma.tags = [ Tag.for_name("Fiction, historical") ]

    run("add_tags", emma, tags: "romance")
    run("remove_tags", emma, tags: "romance")

    expect(emma.reload.tags.map(&:name)).to eq([ "Fiction, historical" ])
  end

  it "overwrites a locked field and keeps it locked" do
    emma.update!(language: "en", locked_fields: [ "language" ])

    run("set_language", emma, language: "de")

    expect(emma.reload.language).to eq("de")
    expect(emma.locked_fields).to include("language")
  end

  it "adds books to the user's own collection, once" do
    collection = create(:collection, user: admin)

    run("add_to_collection", [ emma, persuasion ], collection_id: collection.id)
    operation = run("add_to_collection", [ emma, persuasion ], collection_id: collection.id)

    expect(operation.succeeded_count).to eq(2)
    expect(collection.books).to contain_exactly(emma, persuasion)
  end

  it "fails every book for a collection that belongs to someone else" do
    operation = run("add_to_collection", emma, collection_id: create(:collection).id)

    expect(operation.failed_count).to eq(1)
    expect(operation.failures.first).to include("book_id" => emma.id, "title" => "Emma", "error" => "This collection no longer exists.")
  end

  it "lets a member add to a collection but refuses an action the role no longer allows" do
    member = create(:user)
    collection = create(:collection, user: member)
    expect(run("add_to_collection", emma, user: member, collection_id: collection.id).succeeded_count).to eq(1)

    demoted = create(:user, :admin) # another admin stays, so the demotion is allowed
    admin
    operation = demoted.bulk_operations.create!(action: "set_language", params: { "language" => "fr" }, book_ids: [ emma.id ])
    demoted.update!(role: :member)
    described_class.perform_now(operation)

    expect(operation.reload).to be_failed
    expect(emma.reload.language).to be_nil
    expect(operation.failures.first["error"]).to eq("You are no longer allowed to run this action.")
  end

  it "records a failing book without stopping or rolling back the others" do
    allow(Books::MetadataForm).to receive(:new).and_wrap_original do |original, book, *args|
      original.call(book, *args).tap { |form| allow(form).to receive(:save).and_raise(BulkOperationJob::Refused, "boom") if book.title == "Emma" }
    end

    operation = run("set_language", [ emma, persuasion ], language: "fr")

    expect(operation).to be_completed
    expect([ operation.succeeded_count, operation.failed_count ]).to eq([ 1, 1 ])
    expect(operation.failures).to eq([ { "book_id" => emma.id, "title" => "Emma", "error" => "boom" } ])
    expect(persuasion.reload.language).to eq("fr")
    expect(emma.reload.language).to be_nil
  end

  it "reports an invalid value as a failure" do
    operation = run("set_language", emma, language: "zzzzz")

    expect(operation.failed_count).to eq(1)
    expect(operation.failures.first["error"]).to include("Language")
  end

  it "reports books deleted before the run" do
    operation = admin.bulk_operations.create!(action: "set_language", params: { "language" => "fr" }, book_ids: [ emma.id, persuasion.id ])
    emma.destroy!

    described_class.perform_now(operation)

    expect(operation.reload.failures.first).to include("book_id" => emma.id, "error" => "This book no longer exists.")
    expect(persuasion.reload.language).to eq("fr")
  end

  describe "organizing" do
    it "enqueues the organize jobs of the batch together, only for writable libraries" do
      external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      outside = add_book(title: "Walden", library: external, path: "walden.epub")

      expect { run("set_series", [ emma, persuasion, outside ], series_name: "Austen") }
        .to have_enqueued_job(BookOrganizeJob).exactly(2).times
      expect(BookOrganizeJob).not_to have_been_enqueued.with(outside)
    end

    it "does not reorganize for a field outside the layout" do
      expect { run("set_language", emma, language: "fr") }.not_to have_enqueued_job(BookOrganizeJob)
    end

    it "reorganizes when only the authors changed" do
      expect { run("set_authors", emma, authors: "Jane Austen") }.to have_enqueued_job(BookOrganizeJob).with(emma)
    end
  end

  describe "moving to another library" do
    let(:target) { create(:library, name: "Comics") }

    it "moves the file and keeps the book, its reading data and its folders" do
      collection = create(:collection, user: admin)
      collection.add(emma)
      source = Pathname(emma.absolute_path)
      File.delete(persuasion.absolute_path)

      operation = run("move_to_library", emma, library_id: target.id)

      expect(operation).to have_attributes(status: "completed", succeeded_count: 1, failed_count: 0)
      moved = Book.find(emma.id)
      expect(moved).to have_attributes(library: target, relative_path: "inbox/emma.epub", status: "ready", removed_at: nil)
      expect(File.read(moved.absolute_path)).to eq("content of Emma")
      expect(source.dirname).not_to exist # left empty
      expect(Dir.exist?(library.path)).to be true
      expect(collection.books).to contain_exactly(moved)
      expect(BookOrganizeJob).to have_been_enqueued.with(moved)
    end

    it "never overwrites a file, tracked or not" do
      taken = add_book(title: "Other", library: target, path: "inbox/emma.epub")
      Pathname(target.path).join("inbox/emma (2).epub").write("unknown")

      run("move_to_library", emma, library_id: target.id)

      expect(emma.reload.relative_path).to eq("inbox/emma (3).epub")
      expect(File.read(taken.absolute_path)).to eq("content of Other")
    end

    it "copies the file when the library is on another disk" do
      allow(File).to receive(:link).and_raise(Errno::EXDEV)
      source = emma.absolute_path

      run("move_to_library", emma, library_id: target.id)

      expect(File.read(Book.find(emma.id).absolute_path)).to eq("content of Emma")
      expect(File.exist?(source)).to be false
      expect(Dir.glob("#{target.path}/**/*.snugread-tmp", File::FNM_DOTMATCH)).to be_empty
    end

    it "leaves the file where it was when the book cannot be saved" do
      target
      allow(File).to receive(:delete).and_call_original
      allow_any_instance_of(Book).to receive(:update!).and_raise(ActiveRecord::RecordInvalid) # rubocop:disable RSpec/AnyInstance

      expect(run("move_to_library", emma, library_id: target.id).failed_count).to eq(1)
      expect(emma.reload.library).to eq(library)
      expect(File.file?(emma.absolute_path)).to be true
      expect(Dir.glob("#{target.path}/**/*.epub")).to be_empty
    end

    it "refuses read-only libraries, missing files and books being worked on" do
      read_only = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      outside = add_book(title: "Walden", library: read_only, path: "walden.epub")
      File.delete(persuasion.absolute_path)
      busy = add_book(title: "Busy", activity: "repairing")

      errors = run("move_to_library", [ outside, persuasion, busy ], library_id: target.id).failures.pluck("error")
      expect(errors).to match([ /book is in a read-only library/, /is missing/, /working on this file/ ])
      expect(run("move_to_library", emma, library_id: read_only.id).failures.sole["error"]).to include("no file can be moved into it")
      expect(File.file?(outside.absolute_path)).to be true
    end

    it "is idempotent, and scans of both libraries leave the book alone" do
      2.times { expect(run("move_to_library", emma, library_id: target.id).succeeded_count).to eq(1) }
      [ library, target ].each { LibraryScanJob.perform_now(it) }

      expect(Book.where(title: "Emma").sole).to have_attributes(id: emma.id, library: target, status: "ready")
    end
  end

  describe "removing from the library" do
    it "moves the file to the trash and keeps the book row with its user data" do
      collection = create(:collection, user: admin)
      collection.add(emma)
      path = emma.absolute_path

      operation = run("remove_from_library", emma)

      expect(operation.succeeded_count).to eq(1)
      expect(emma.reload.removed_at).to be_present
      expect(File.exist?(path)).to be false
      backup = FileBackup.last
      expect(backup.reason).to eq("removed")
      expect(backup.details).to include("book_id" => emma.id, "title" => "Emma", "removed_by_id" => admin.id)
      expect(File.read(backup.backup_path)).to eq("content of Emma")
      expect(CollectionBook.count).to eq(1)
    end

    it "refuses books of a read-only external library and leaves the file" do
      external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      outside = add_book(title: "Walden", library: external, path: "walden.epub")

      operation = run("remove_from_library", [ emma, outside ])

      expect([ operation.succeeded_count, operation.failed_count ]).to eq([ 1, 1 ])
      expect(operation.failures.first["error"]).to include("read-only")
      expect(File.file?(outside.absolute_path)).to be true
      expect(Book.exists?(outside.id)).to be true
      expect(FileBackup.count).to eq(1)
    end

    it "refuses a read-only book whose file is unreachable but not yet marked missing" do
      external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      outside = add_book(title: "Walden", library: external, path: "walden.epub")
      File.delete(outside.absolute_path)

      expect(run("remove_from_library", outside).failed_count).to eq(1)
      expect(Book.exists?(outside.id)).to be true
    end

    it "only destroys the record of a missing book" do
      missing = add_book(title: "Gone")
      File.delete(missing.absolute_path)
      missing.update!(status: "missing")

      expect(run("remove_from_library", missing).succeeded_count).to eq(1)
      expect(Book.exists?(missing.id)).to be false
      expect(FileBackup.count).to eq(0)
    end

    it "is idempotent when run again" do
      operation = admin.bulk_operations.create!(action: "remove_from_library", book_ids: [ emma.id ])

      described_class.perform_now(operation)
      described_class.perform_now(operation)

      expect(operation.reload).to be_completed
      expect([ operation.succeeded_count, operation.failed_count ]).to eq([ 1, 0 ])
      expect(FileBackup.count).to eq(1)
    end
  end

  it "broadcasts the summary to the owner" do
    expect { run("set_language", emma, language: "fr") }.to have_broadcasted_to("#{admin.to_gid_param}:bulk_operations").at_least(:once)
  end

  it "ends failed on an unexpected error" do
    operation = admin.bulk_operations.create!(action: "set_language", params: { "language" => "fr" }, book_ids: [ emma.id ])
    allow(Books::MetadataForm).to receive(:new).and_raise(RuntimeError, "unexpected")

    expect { described_class.perform_now(operation) }.to raise_error(RuntimeError)
    expect(operation.reload).to be_failed
    expect(operation.finished_at).to be_present
  end

  describe "identify" do
    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      stub_request(:get, %r{openlibrary\.org}).to_return(body: { docs: [] }.to_json)
      stub_request(:get, %r{googleapis\.com}).to_return(body: { totalItems: 0 }.to_json)
      stub_bnf
      use_ai_backend(:claude)
    end

    it "is a dry run: answers wait in the review queue, failures are listed, the summary moves book by book" do
      stub_request(:post, AiIdentificationStubs::ANTHROPIC_URL)
        .to_return({ status: 200, headers: { "Content-Type" => "application/json" }, body: claude_body(ai_answer("title" => "Emma", "authors" => [ "Jane Austen" ])) },
                   { status: 200, headers: { "Content-Type" => "application/json" }, body: claude_body(nil, stop_reason: "refusal") })

      allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to).and_call_original
      operation = run("identify", [ emma, persuasion ])
      # Start, each book, finish.
      expect(Turbo::StreamsChannel).to have_received(:broadcast_replace_to).with([ admin, :bulk_operations ], any_args).exactly(4).times

      expect(operation).to have_attributes(status: "completed", succeeded_count: 1, failed_count: 1)
      expect(operation.failures.sole).to include("title" => "Persuasion", "error" => "The AI could not tell which book this is.")
      expect(emma.reload.ai_suggestion).to include("title" => "Emma", "authors" => [ "Jane Austen" ])
      expect(emma.title).to eq("Emma")
      expect(BookOrganizeJob).not_to have_been_enqueued
    end

    it "refuses every book when AI identification is off" do
      Setting.instance.update!(ai_identification: false)

      operation = run("identify", [ emma ])

      expect(operation.failures.sole["error"]).to eq("AI identification is turned off in Settings.")
      expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL)).not_to have_been_made
    end
  end
end
