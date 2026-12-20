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
      expect { create(:book, library:) }.to have_enqueued_job(LiveUpdatesJob)
      book = create(:book, library:)
      clear_enqueued_jobs

      expect { book.update!(status: :ready) }.to have_enqueued_job(LiveUpdatesJob)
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

    it "leaves the metadata lookup out: only the book pills show it" do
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

  describe ".broadcast" do
    it "refreshes book pages, replaces the indicator for members and admins and the attention badge for admins" do
      create(:book, library:, status: :pending)

      expect { described_class.broadcast }
        .to have_broadcasted_to("books").with { |data| expect(data).to include("action=\"refresh\"") }
        .and have_broadcasted_to("activity:admin").exactly(2) # the indicator and the attention badge
        .and have_broadcasted_to("activity:member")
    end
  end
end
