require "rails_helper"

RSpec.describe Books::LiveUpdates do
  include ActiveJob::TestHelper

  let(:library) { create(:library) }

  before { Rails.cache.clear }

  describe ".notify" do
    it "schedules one broadcast for a burst of changes" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      expect { 50.times { described_class.notify } }.to have_enqueued_job(LiveUpdatesJob).exactly(:once)
    end

    it "is triggered when a book is created and when its state changes" do
      library # its creation queues a scan, announced as background work
      expect { create(:book, library:) }.to have_enqueued_job(LiveUpdatesJob).with(no_args)
      book = create(:book, library:)
      clear_enqueued_jobs

      expect { book.update!(status: :ready) }.to have_enqueued_job(LiveUpdatesJob).with(no_args)
      clear_enqueued_jobs
      expect { book.track(:organizing) }.to have_enqueued_job(LiveUpdatesJob)
      expect(book.reload.live_state).to eq(:organizing)
    end
  end

  describe ".activity" do
    it "is idle without pending books" do
      create(:book, library:, status: :ready, analyzed_at: Time.current)
      expect(described_class.activity).not_to be_active
    end

    it "does not count the metadata lookup as books being analyzed" do
      create(:book, library:, status: :ready, analyzed_at: Time.current, activity: "enriching")
      expect(described_class.activity).not_to be_active
    end

    it "counts the finished and failed books of the current batch" do
      create(:book, library:, status: :ready, analyzed_at: 1.day.ago, updated_at: 1.day.ago)
      create_list(:book, 2, library:, status: :pending)
      create(:book, library:, status: :ready, analyzed_at: Time.current)
      create(:book, library:, status: :failed, analyzed_at: Time.current, error_message: "boom")

      activity = described_class.activity

      expect(activity).to have_attributes(total: 4, done: 2, failed: 1)
      expect(activity.running.size).to eq(2)
      expect(activity.failures.size).to eq(1)
    end
  end

  it "is told of every job queued or started, but not of its own" do
    expect { SearchIndexJob.perform_later(0) }.to have_enqueued_job(LiveUpdatesJob).with(refresh: false)
    clear_enqueued_jobs
    expect { SearchIndexJob.perform_now(0) }.to have_enqueued_job(LiveUpdatesJob).with(refresh: false)
    clear_enqueued_jobs
    expect { LiveUpdatesJob.perform_now(refresh: false) }.not_to have_enqueued_job
  end

  describe ".broadcast" do
    it "refreshes book pages, replaces the indicator for members and admins and the attention badge for admins" do
      create(:book, library:, status: :pending)

      expect { described_class.broadcast }
        .to have_broadcasted_to("books").with { |data| expect(data).to include("action=\"refresh\"") }
        .and have_broadcasted_to("activity:admin").exactly(1)
        .and have_broadcasted_to("activity_indicator:admin:en").with { |data| expect(data).to include("Analyzing 0 of 1 books") }
        .and have_broadcasted_to("activity_indicator:member:fr").with { |data| expect(data).to include("Analyse de 0 livres sur 1") }
    end

    it "updates only the indicator for background work, and again until the work is over" do
      job = solid_queue_job(SearchIndexJob.new(1), :running)

      expect { described_class.broadcast(refresh: false) }
        .to have_broadcasted_to("activity_indicator:member:en").with { |data| expect(data).to include("Indexing for search") }
        .and have_broadcasted_to("books").exactly(0)
        .and have_enqueued_job(LiveUpdatesJob).with(refresh: false)

      job.destroy!
      expect { described_class.broadcast(refresh: false) }.not_to have_enqueued_job(LiveUpdatesJob)
    end
  end
end
