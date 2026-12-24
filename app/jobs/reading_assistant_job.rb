# Answers an AssistantRequest, one call to the model per run: a long book gives way to the other requests between
# two steps, and a restart loses one step at most. One at a time on the whole server, for small local models. What
# the user has read is worked out again at each run.
class ReadingAssistantJob < ApplicationJob
  # Mostly waits for the network. The queue of the metadata lookups would keep a reader waiting behind an import.
  queue_as :default
  limits_concurrency to: 1, key: "reading_assistant", duration: 5.minutes

  discard_on ActiveJob::DeserializationError

  def perform(request)
    return unless request.pending?
    return request.destroy! unless Setting.reading_assistant?

    source = LanguageModel.backend::SOURCE
    if (deadline = Enrichment.cooling_until(source))
      return try_again(request, deadline)
    end

    more = request.advance
    request.update!(status: more ? :pending : :ready, attempts: 0, retry_at: nil, updated_at: Time.current)
    self.class.perform_later(request) if more
  rescue Enrichment::RateLimited, Enrichment::TemporaryError => e
    try_again(request, Enrichment.cool_down(source, e))
  rescue *LOCK_ERRORS
    raise # retried by ApplicationJob
  rescue ReadingAssistant::NoAnswer
    request.update!(status: :failed)
  rescue StandardError => e
    Rails.logger.error("Reading assistant failed for request #{request.id}: #{e.class}")
    request.update_columns(status: "failed", updated_at: Time.current)
  end

  private

  def try_again(request, deadline)
    return request.update!(status: :unavailable, retry_at: nil) if request.attempts >= AssistantRequest::ATTEMPTS

    request.update!(attempts: request.attempts + 1, retry_at: deadline)
    self.class.set(wait_until: deadline).perform_later(request)
  end
end
