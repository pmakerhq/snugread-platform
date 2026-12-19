namespace :snugread do
  namespace :search do
    desc "Rebuild the full-text search index from scratch"
    task rebuild: :environment do
      BookSearchEntry.connection.execute("DELETE FROM book_search_entries")
      Book.update_all(search_indexed_at: nil)
      Book.browsable.in_batches(of: 500) do |batch|
        ActiveJob.perform_all_later(batch.ids.map { SearchIndexJob.new(_1) })
      end
      puts "Reindexing #{Book.browsable.count} books"
    end
  end
end
