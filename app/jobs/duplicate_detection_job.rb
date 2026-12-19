# Flags the groups a book belongs to (or just left). Idempotent: the unique index on
# [kind, match_key] makes a second run create nothing.
class DuplicateDetectionJob < ApplicationJob
  LAST_RUN_CACHE_KEY = "snugread/duplicates/last_run_at".freeze

  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(book_id, old_match_keys = [])
    book = Book.find(book_id)
    keys = book.removed_at ? [] : DuplicateGroup.keys_for(book)
    keys.each do |kind, key|
      group = DuplicateGroup.new(kind:, match_key: key)
      DuplicateGroup.create_or_find_by!(kind:, match_key: key) if group.viable?
    end
    DuplicateGroup.where(match_key: old_match_keys + keys.map(&:last)).find_each(&:refresh!)
    Rails.cache.write(LAST_RUN_CACHE_KEY, Time.current)
  end
end
