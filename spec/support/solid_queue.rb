# Production keeps Solid Queue in its own database; tests run jobs with the :test adapter. Specs that
# read the queue (the Activity page) get its tables in the test database, created once.
module SolidQueueHelpers
  # A job as Solid Queue stores it, then moved to the given state.
  def solid_queue_job(active_job, state = :ready, scheduled_at: Time.current, error: nil)
    job = SolidQueue::Job.enqueue(active_job, scheduled_at:)
    case state
    when :running then job.ready_execution.destroy! && SolidQueue::ClaimedExecution.create!(job:, process: solid_queue_process)
    when :failed then job.ready_execution.destroy! && job.failed_with(error || StandardError.new("boom"))
    when :finished then job.ready_execution.destroy! && job.update!(finished_at: Time.current)
    end
    job
  end

  def solid_queue_process
    @solid_queue_process ||= SolidQueue::Process.create!(kind: "Worker", last_heartbeat_at: Time.current, pid: 1, hostname: "test", name: "worker-test")
  end
end

RSpec.configure do |config|
  config.include SolidQueueHelpers

  config.before(:suite) do
    unless SolidQueue::Job.table_exists?
      ActiveRecord::Migration.suppress_messages { load Rails.root.join("db/queue_schema.rb") }
      SolidQueue::Record.reset_column_information
    end
  end
end
