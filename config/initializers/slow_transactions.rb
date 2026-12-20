# SQLite allows one writer at a time: a transaction that lasts makes every other writer wait, and past
# the busy timeout (config/database.yml) they fail with "database is locked". Each transaction longer
# than SNUGREAD_SLOW_TRANSACTION_MS (default 1000, 0 turns it off) is logged with the job or controller
# that ran it, so the logs name what held, or waited for, the lock.
threshold = ENV.fetch("SNUGREAD_SLOW_TRANSACTION_MS", 1000).to_i

if threshold.positive?
  ActiveSupport::Notifications.subscribe("transaction.active_record") do |event|
    next if event.duration < threshold

    context = ActiveSupport::ExecutionContext.to_h
    owner = context[:job]&.class&.name || context[:controller]&.then { "#{_1.class.name}##{_1.action_name}" } || "unknown"
    database = event.payload[:connection]&.pool&.db_config&.name
    Rails.logger.warn("Slow transaction: #{event.duration.round} ms on #{database} by #{owner} (#{event.payload[:outcome]})")
  end
end
