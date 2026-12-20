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

  it "discards a deleted book" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  it "retries rate limits and outages without touching the book" do
    allow(Enrichment::Run).to receive(:call).and_raise(Enrichment::TemporaryError, "HTTP 503")

    expect { described_class.perform_now(book.id) }.to have_enqueued_job(described_class)
    expect(book.reload).to have_attributes(enriched_at: nil, status: "pending")
  end

  it "honors Retry-After" do
    allow(Enrichment::Run).to receive(:call).and_raise(Enrichment::RateLimited.new(retry_after: 120))

    expect { described_class.perform_now(book.id) }.to have_enqueued_job(described_class).at(a_value_within(3.seconds).of(2.minutes.from_now))
  end

  it "logs and ends after the last attempt, never failing the book" do
    allow(Enrichment::Run).to receive(:call).and_raise(Enrichment::RateLimited)
    allow(Rails.logger).to receive(:warn)
    job = described_class.new(book.id).tap { _1.exception_executions = { [ Enrichment::RateLimited, Enrichment::TemporaryError ].to_s => described_class::ATTEMPTS - 1 } }

    expect { job.perform_now }.not_to raise_error
    expect(Rails.logger).to have_received(:warn).with(/gave up/)
    expect(book.reload).to have_attributes(status: "pending", enriched_at: be_present)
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
end
