# Finds when each sentence of a book is read in its audiobook: a few minutes of audio per run go to the transcription server,
# then the job queues itself again. It gives way to other jobs between two pieces, stops when asked, and a restart
# loses one piece at most. One at a time on the whole server.
class AudiobookAlignmentJob < ApplicationJob
  # Mostly waits for the network, like ReadingAssistantJob.
  queue_as :default
  queue_with_priority 50
  limits_concurrency to: 1, key: "audiobook_alignment", duration: 20.minutes

  discard_on ActiveJob::DeserializationError

  PIECE = 5.minutes.to_f
  # With pieces like these a chapter of music or credits is not the end.
  TRIES = 6
  RETRY_AFTER = [ 1.minute, 5.minutes, 15.minutes ].freeze

  def perform(book)
    alignment = AudiobookAlignment.running.find_by(book:) or return
    return finish(alignment, :stopped) unless Setting.transcription?

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    piece = Audiobooks::Piece.at(alignment.audiobook, alignment.listened, PIECE)
    return finish(alignment, alignment.sentences.any? ? :done : :failed, "no_match") unless piece

    segments = piece.cut { |path| Audiobooks::Transcriber.call(path, language: Extractors.language(book.language)) }
    found = Audiobooks::SentenceMatch.new(Audiobooks::SentenceMatch.sentences(book)).call(piece.shift(segments))
    advance(alignment, piece, found, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
  rescue Audiobooks::Transcriber::Unavailable => e
    try_again(alignment, e)
  rescue Audiobooks::Transcriber::Refused, Audiobooks::Piece::Unreadable => e
    Rails.logger.warn("Audiobook alignment of book #{book.id}: #{e.class}: #{e.message}")
    finish(alignment, :failed, e.is_a?(Audiobooks::Piece::Unreadable) ? "unreadable" : "refused")
  end

  private

  # Nothing is written when the alignment was stopped, or dropped with the text, while the server listened.
  def advance(alignment, piece, found, seconds)
    current = AudiobookAlignment.running.find_by(id: alignment.id) or return
    sentences = merge(current.sentences, found)
    tried = (piece.finish / PIECE).floor
    return finish(current, :failed, "no_match") if sentences.empty? && tried >= TRIES

    current.update!(sentences:, listened: piece.finish, seconds_spent: current.seconds_spent + seconds, attempts: 0, retry_at: nil)
    refresh(current)
    self.class.perform_later(current.book)
  end

  # Both columns grow: a piece that seems to be from an earlier page was matched by mistake.
  def merge(sentences, found)
    last = sentences.last
    sentences + (last ? found.select { |time, start, _| time > last[0] && start >= last[2] - 1e-6 } : found)
  end

  def try_again(alignment, error)
    return finish(alignment, :failed, "unavailable") if alignment.attempts >= AudiobookAlignment::ATTEMPTS

    wait = RETRY_AFTER[alignment.attempts]
    Rails.logger.info("Audiobook alignment waits #{wait.inspect}: #{error.message}")
    alignment.update!(attempts: alignment.attempts + 1, retry_at: wait.from_now)
    self.class.set(wait:).perform_later(alignment.book)
  end

  def finish(alignment, status, error_code = nil)
    changed = AudiobookAlignment.running.where(id: alignment.id).update_all(status: status.to_s, error_code: (error_code if status == :failed), retry_at: nil, updated_at: Time.current)
    return if changed.zero?

    alignment.book.touch
    refresh(alignment)
  end

  def refresh(alignment) = alignment.book.broadcast_refresh_to([ alignment.book, :metadata ])
end
