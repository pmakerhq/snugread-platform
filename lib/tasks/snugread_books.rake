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
