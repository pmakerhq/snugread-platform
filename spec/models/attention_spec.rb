require "rails_helper"

RSpec.describe Attention, :library_roots do
  it "counts what waits for an admin" do
    create(:book, status: "failed")
    create(:book, ai_suggestion: { "title" => "Moby-Dick" })
    solid_queue_job(SearchIndexJob.new(1), :failed)

    counts = described_class.counts

    expect(counts).to have_attributes(problem_files: 1, reviews: 1, duplicates: 0, failed_jobs: 1)
    expect(counts.total).to eq(3)
  end

  it "updates every badge of open admin pages" do
    expect { described_class.broadcast }.to have_broadcasted_to("activity:admin").from_channel(Turbo::StreamsChannel)
  end
end
