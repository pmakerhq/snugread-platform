require "rails_helper"

RSpec.describe MetadataEnrichmentJob, :library_roots do
  let(:book) { create(:book, library: create(:library), isbn: EnrichmentStubs::ISBN) }

  it "runs on its own queue with a single instance-wide slot" do
    expect(described_class.new(book.id).queue_name).to eq("enrichment")
    expect(described_class.concurrency_limit).to eq(1)
    expect(described_class.concurrency_key.to_s).to include("metadata_enrichment")
  end

  it "enriches, sets enriched_at even when nothing is found, and broadcasts" do
    allow(Enrichment::Run).to receive(:call).and_return(0)

    expect { described_class.perform_now(book.id) }.to have_broadcasted_to(Turbo::StreamsChannel.send(:stream_name_from, [ book, :metadata ])).at_least(:once)

    expect(book.reload.enriched_at).to be_within(5.seconds).of(Time.current)
  end

  it "retries on a locked database instead of finishing the book" do
    allow(Enrichment::Run).to receive(:call).and_raise(ActiveRecord::StatementTimeout, "database is locked")

    expect { described_class.perform_now(book.id) }.to have_enqueued_job(described_class).with(book.id)

    expect(book.reload.enriched_at).to be_nil
  end

  it "discards a deleted book" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  describe "rate limits" do
    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      stub_open_library_isbn
      stub_request(:get, /covers\.openlibrary\.org/).to_return(status: 404)
      stub_bnf
    end

    it "finishes with what the others found when one provider is rate limited" do
      stub_request(:get, /googleapis/).to_return(status: 429)
      book.update!(activity: "enriching")

      expect { described_class.perform_now(book.id) }.not_to have_enqueued_job(described_class)

      expect(book.reload).to have_attributes(title: "Pride and Prejudice", activity: nil, enriched_at: be_present)
      expect(BookOrganizeJob).to have_been_enqueued.with(book)
    end

    it "shows the book as ready and looks it up again once, after the earliest cooldown, when no provider answers" do
      stub_request(:get, /openlibrary\.org|catalogue\.bnf\.fr/).to_return(status: 429)
      stub_request(:get, /googleapis/).to_return(status: 429, headers: { "Retry-After" => "300" })

      expect { described_class.perform_now(book.id) }.to have_enqueued_job(described_class).with(book.id, 1).exactly(:once)
        .at(a_value_within(5.seconds).of(5.minutes.from_now))
      expect(book.reload).to have_attributes(activity: nil, enriched_at: nil, status: "pending")
      expect(BookOrganizeJob).not_to have_been_enqueued
    end

    it "gives up after the last round so the automatic pass does not loop" do
      allow(Enrichment::Run).to receive(:call).and_raise(Enrichment::Unavailable.new(1.minute.from_now))
      allow(Rails.logger).to receive(:warn)

      expect { described_class.perform_now(book.id, described_class::ROUNDS) }.not_to have_enqueued_job(described_class)
      expect(Rails.logger).to have_received(:warn).with(/gave up/)
      expect(book.reload).to have_attributes(enriched_at: be_present, activity: nil)
    end

    it "drops a waiting lookup superseded by a newer job for the same book" do
      allow(Enrichment::Run).to receive(:call).and_raise(Enrichment::Unavailable.new(1.minute.from_now))
      described_class.perform_now(book.id)
      waiting = ActiveJob::Base.queue_adapter.enqueued_jobs.last
      allow(Enrichment::Run).to receive(:call).and_return(0)
      described_class.perform_now(book.id) # a click meanwhile

      ActiveJob::Base.execute(waiting)

      expect(Enrichment::Run).to have_received(:call).twice # the first run and the click, not the waiting one
    end
  end

  it "clears the step of books stalled on a rate limit before the upgrade" do
    book.update!(activity: "enriching")
    other = create(:book, library: book.library, activity: "organizing")

    described_class.release_stalled_books

    expect([ book.reload.activity, other.reload.activity ]).to eq([ nil, "organizing" ])
  end

  it "shows the enriching step while it runs, and clears it after an unexpected error" do
    allow(Enrichment::Run).to receive(:call) do
      expect(book.reload.activity).to eq("enriching")
      raise Enrichment::BlockedHost, "nope"
    end
    allow(Rails.logger).to receive(:error)

    expect { described_class.perform_now(book.id) }.not_to raise_error
    expect(book.reload).to have_attributes(activity: nil, enriched_at: be_present)
  end

  describe "automatic pass" do
    it "is enqueued by the analysis unless SNUGREAD_AUTO_ENRICH=false, once per book" do
      allow(Extractors).to receive(:for).and_return(nil)
      expect { BookAnalysisJob.perform_now(book) }.to have_enqueued_job(described_class).with(book.id)

      stub_const("ENV", ENV.to_hash.merge("SNUGREAD_AUTO_ENRICH" => "false"))
      expect { BookAnalysisJob.perform_now(book) }.not_to have_enqueued_job(described_class)

      stub_const("ENV", ENV.to_hash.merge("SNUGREAD_AUTO_ENRICH" => "true"))
      book.update!(enriched_at: Time.current)
      expect { BookAnalysisJob.perform_now(book) }.not_to have_enqueued_job(described_class)
    end
  end

  it "looks up again, once on upgrade, the books named after their file and without ISBN" do
    path_only = create(:book, status: "ready", isbn: nil).tap { _1.assign_metadata(Extractors::Result.new(title: "asterix12"), source: "path") }
    create(:book, status: "ready", isbn: nil).assign_metadata(Extractors::Result.new(title: "Emma"), source: "file")
    create(:book, status: "ready", isbn: EnrichmentStubs::ISBN)

    expect { described_class.identify_unidentified_books }.to have_enqueued_job(described_class).with(path_only.id).exactly(:once)
  end
end
