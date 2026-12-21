# Writes into their files the corrections found before "Write corrected metadata into files" was on:
# only books identified afterwards are written on their own. Queued when the setting is turned on (and
# once on upgrade if it already was); each write is idempotent and runs one at a time per library.
class MetadataWriteBackCatchUpJob < ApplicationJob
  queue_as :maintenance

  def perform
    return unless Setting.write_corrections?

    Book.where(removed_at: nil, status: %w[ pending ready ], format: MetadataWriteBackJob::WRITERS.keys).includes(:library).find_each do |book|
      MetadataWriteBackJob.perform_later(book) if MetadataWriteBackJob.eligible?(book)
    end
  end
end
