namespace :snugread do
  namespace :books do
    desc "Re-analyze ready books that have no reading time yet (idempotent)"
    task reading_time: :environment do
      scope = Book.ready.where(estimated_reading_minutes: nil)
      scope.in_batches(of: 500) { |batch| ActiveJob.perform_all_later(batch.map { BookAnalysisJob.new(_1) }) }
      puts "Enqueued analysis for #{scope.count} books"
    end
  end
end

namespace :snugread do
  namespace :comics do
    desc "Enqueue page hashing for CBZ/CBR books that have no comic_pages yet (idempotent)"
    task hash_pages: :environment do
      scope = Book.ready.where(format: %w[ cbz cbr ], removed_at: nil).where.not(id: ComicPage.select(:book_id))
      scope.in_batches(of: 500) { |batch| ActiveJob.perform_all_later(batch.pluck(:id).map { ComicPageHashJob.new(_1) }) }
      puts "Enqueued page hashing for #{scope.count} books"
    end
  end
end
