# A job that raised may have failed for good: the attention badge recounts.
ActiveSupport::Notifications.subscribe("perform.active_job") do |event|
  Attention.changed if event.payload[:exception_object]
end
