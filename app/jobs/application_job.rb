class ApplicationJob < ActiveJob::Base
  # SQLite allows one writer at a time; a writer that waited past the busy timeout is retried, never
  # lost. Rails surfaces a locked database as ActiveRecord::StatementTimeout.
  LOCK_ERRORS = [ ActiveRecord::StatementTimeout, SQLite3::BusyException ].freeze
  retry_on(*LOCK_ERRORS, wait: :polynomially_longer, attempts: 10)

  # Most jobs are safe to ignore if the underlying records are no longer available
  # discard_on ActiveJob::DeserializationError
end
