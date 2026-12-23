# Digests of the books imported before KOReader sync, earlier versions kept in the backups included.
# Runs once on upgrade; idempotent, and reads 12 KB per file at most.
class BookDigestBackfillJob < ApplicationJob
  queue_as :maintenance

  def perform
    Book.where(removed_at: nil).where.not(status: "missing").includes(:library, :file_backups).find_each do |book|
      BookDigest.record(book, paths: [ book.readable_path, *book.file_backups.map(&:backup_path) ].compact)
    end
  end
end
