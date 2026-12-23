class ApplicationJob < ActiveJob::Base
  # SQLite allows one writer at a time; a writer that waited past the busy timeout is retried, never
  # lost. Rails surfaces a locked database as ActiveRecord::StatementTimeout.
  LOCK_ERRORS = [ ActiveRecord::StatementTimeout, SQLite3::BusyException ].freeze
  retry_on(*LOCK_ERRORS, wait: :polynomially_longer, attempts: 10)

  # The header activity indicator follows every job, except the one that refreshes it. A job can also
  # become ready without being enqueued here (bulk enqueue, delayed retry), hence before_perform.
  after_enqueue :announce_work
  before_perform :announce_work

  # Most jobs are safe to ignore if the underlying records are no longer available
  # discard_on ActiveJob::DeserializationError

  private
    def announce_work = Books::LiveUpdates.work_changed
end
