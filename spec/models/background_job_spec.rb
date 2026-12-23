require "rails_helper"

RSpec.describe BackgroundJob, :library_roots do
  let(:book) { create(:book, title: "Astérix tome 36") }

  it "names known jobs in plain words and humanizes unknown ones" do
    expect(described_class.label_for("MetadataEnrichmentJob")).to eq("Looking up metadata")
    expect(described_class.label_for("SearchIndexJob")).to eq("Indexing for search")
    expect(described_class.label_for("SolidQueue::RecurringJob")).to eq("Scheduled maintenance")
    expect(described_class.label_for("Imports::FancyCleanupJob")).to eq("Fancy cleanup job")
    I18n.with_locale(:fr) { expect(described_class.label_for("MetadataEnrichmentJob")).to eq("Recherche des métadonnées") }
  end

  it "finds the book of a job given a record or a book id" do
    solid_queue_job(BookAnalysisJob.new(book), :running)
    solid_queue_job(SearchIndexJob.new(book.id), :running)

    expect(described_class.running.map(&:subject)).to eq([ book, book ])
    expect(described_class.running.first.subject_name).to eq("Astérix tome 36")
  end

  it "groups waiting jobs per kind, the largest first, without live page refreshes" do
    2.times { solid_queue_job(SearchIndexJob.new(book.id)) }
    solid_queue_job(MetadataEnrichmentJob.new(book.id))
    solid_queue_job(LiveUpdatesJob.new)

    expect(described_class.waiting.map { [ it.class_name, it.count ] }).to eq([ [ "SearchIndexJob", 2 ], [ "MetadataEnrichmentJob", 1 ] ])
  end

  it "counts the running and waiting work per kind, with the progress of bulk operations" do
    operation = BulkOperation.create!(user: create(:user, :admin), action: "set_language", book_ids: [ book.id, 0, 1 ], succeeded_count: 1, failed_count: 1)
    solid_queue_job(BulkOperationJob.new(operation), :running)
    solid_queue_job(SearchIndexJob.new(book.id), :running)
    solid_queue_job(SearchIndexJob.new(book.id))
    solid_queue_job(DuplicateDetectionJob.new(book.id), scheduled_at: 10.minutes.from_now)
    solid_queue_job(LiveUpdatesJob.new)

    expect(described_class.work.map { [ it.class_name, it.count, it.progress ] }).to eq([ [ "SearchIndexJob", 2, nil ], [ "BulkOperationJob", 1, [ 2, 3 ] ] ])
  end

  describe "#wait_reason" do
    def scheduled(active_job) = solid_queue_job(active_job, scheduled_at: 10.minutes.from_now) && described_class.scheduled.last

    it "tells a provider cooldown from a database retry and a plain delay" do
      expect(scheduled(MetadataEnrichmentJob.new(book.id, 1)).wait_reason).to eq(:cooling_down)

      retried = SearchIndexJob.new(book.id).tap { it.exception_executions = { "[ActiveRecord::StatementTimeout, SQLite3::BusyException]" => 1 } }
      expect(scheduled(retried).wait_reason).to eq(:database_busy)

      expect(scheduled(LibraryScanJob.new(book.library)).wait_reason).to eq(:later)
    end
  end

  it "explains a failure in plain words" do
    solid_queue_job(SearchIndexJob.new(book.id), :failed, error: ActiveRecord::StatementTimeout.new("SQLite3::BusyException: database is locked"))
    solid_queue_job(MetadataEnrichmentJob.new(book.id), :failed, error: Net::ReadTimeout.new)

    expect(described_class.failed.map(&:failure_reason)).to contain_exactly(:database_busy, :unreachable)
  end
end
