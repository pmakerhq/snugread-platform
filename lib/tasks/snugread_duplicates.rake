namespace :snugread do
  namespace :duplicates do
    desc "Recompute duplicate keys and rebuild duplicate groups for all books"
    task rebuild: :environment do
      Book.find_each { |book| book.update_columns(duplicate_key: Books::DuplicateKey.for(book)) }
      Book.where(removed_at: nil).find_each { |book| DuplicateDetectionJob.perform_now(book.id) }
      DuplicateGroup.prune!
      puts "#{DuplicateGroup.count} duplicate groups"
    end
  end
end
