require "rails_helper"

RSpec.describe ActiveStorage::AnalyzeJob do
  it "retries on a locked database instead of failing" do
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("x"), filename: "x.txt")
    allow(blob).to receive(:analyze).and_raise(ActiveRecord::StatementTimeout, "database is locked")

    expect { described_class.perform_now(blob) }.to have_enqueued_job(described_class)
  end
end
