# Writing metadata into a PDF without an information dictionary always failed. Those jobs are run again
# (once, on boot via db:prepare); a write is idempotent, so any other failed one can be tried again too.
class RetryFailedWriteBacks < ActiveRecord::Migration[8.1]
  def up
    return unless SolidQueue::FailedExecution.table_exists?

    SolidQueue::FailedExecution.joins(:job).where(job: { class_name: "MetadataWriteBackJob" }).find_each(&:retry)
  end

  def down
  end
end
