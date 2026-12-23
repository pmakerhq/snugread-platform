require "rails_helper"
require Rails.root.join("db/migrate/20261224090000_retry_failed_write_backs")

RSpec.describe RetryFailedWriteBacks do
  it "runs failed write-backs again and leaves the other failed jobs alone" do
    write_back = solid_queue_job(MetadataWriteBackJob.new(create(:book)), :failed)
    other = solid_queue_job(DatabaseBackupJob.new, :failed)

    described_class.new.tap { it.verbose = false }.up

    expect(SolidQueue::FailedExecution.pluck(:job_id)).to eq([ other.id ])
    # Queued again: blocked, not ready, because the helper never releases the per-library limit it took.
    expect(SolidQueue::BlockedExecution.pluck(:job_id)).to eq([ write_back.id ])
  end
end
