# Computes the vectors behind search by meaning and the map, a little at a time: what every book is about and how it
# begins, then the passages somebody has read, then the map. Each run works for a few seconds and queues itself
# again, so a restart loses one batch at most and a large library never holds back the full-text index, which
# shares the queue and goes first. It rests as long as it worked: a small server stays usable.
class MeaningIndexJob < ApplicationJob
  queue_as :search
  queue_with_priority 60
  limits_concurrency to: 1, key: "meaning_index", duration: 15.minutes

  RUN = 20.seconds
  BOOKS = 8
  PASSAGES = 16
  # Shown on the settings page until a run succeeds.
  PROBLEM = "meaning_index/problem".freeze

  # Ollama is restarting, busy or lacks the model: it goes on once it answers.
  retry_on Enrichment::TemporaryError, wait: 10.minutes, attempts: :unlimited

  class << self
    # Every hour, and as soon as a book was indexed. One job does it all, so none is added to those that wait.
    def wake = (perform_later if Setting.search_by_meaning? && !waiting?)

    def problem = Rails.cache.read(PROBLEM)

    private

    def waiting?
      return false unless BackgroundJob.available?

      SolidQueue::Job.where(class_name: name, finished_at: nil).where.missing(:claimed_execution).exists?
    end
  end

  def perform
    return unless Setting.search_by_meaning?

    stop = RUN.from_now
    while (more = step) && Time.current < stop
    end
    Rails.cache.delete(PROBLEM)
    more ? self.class.wake : LibraryMap.refresh
  rescue Enrichment::TemporaryError => e
    Rails.cache.write(PROBLEM, e.is_a?(Embeddings::UnknownModel) ? "unknown_model" : "unreachable")
    raise
  end

  private

  # False when there is nothing left to do.
  def step
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    worked = describe || read_on
    rest(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) if worked
    worked
  rescue ActiveRecord::InvalidForeignKey, ActiveRecord::RecordNotFound
    true # the book changed or left meanwhile
  end

  def describe
    books = BookMeaning.missing.limit(BOOKS).includes(:authors, :series, :tags).to_a
    BookMeaning.describe(books) if books.any?
    books.any?
  end

  # As far as the reader who is furthest: nobody else sees more than they have read themselves.
  def read_on
    @behind ||= BookMeaning.behind
    meaning, sections = @behind.first
    return false unless meaning

    @behind.shift unless meaning.read_on(sections, limit: PASSAGES)
    true
  end

  def rest(seconds) = sleep(seconds)
end
