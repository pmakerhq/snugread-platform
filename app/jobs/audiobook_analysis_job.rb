# Reads the length and the chapters of an audiobook, then finds where they are in the book it is attached to. Runs when the
# scan finds or changes one, when it is attached, and when the text of its book was read again.
class AudiobookAnalysisJob < ApplicationJob
  queue_as :analysis
  # Quick, and an admin may be waiting for it: before the analyses of an import.
  queue_with_priority(-10)
  limits_concurrency to: 1, key: ->(audiobook) { audiobook }

  discard_on ActiveJob::DeserializationError

  def perform(audiobook)
    probe(audiobook) unless audiobook.duration
    if audiobook.ready? && audiobook.book
      audiobook.update!(places: Audiobooks::ChapterMatch.call(audiobook))
      audiobook.book.touch
    end
    audiobook.book&.broadcast_refresh_to([ audiobook.book, :metadata ])
  end

  private

  def probe(audiobook)
    paths = audiobook.tracks.each_index.map { audiobook.track_path(_1) }
    audiobook.update!(status: :ready, error_code: nil, **Audiobooks::Probe.call(paths, tracks: audiobook.tracks))
  rescue Audiobooks::Probe::Failed => e
    audiobook.update!(status: :failed, error_code: e.code)
  end
end
