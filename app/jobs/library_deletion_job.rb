# Deletes a library and its books from the database (Library#destroy_with_books!); the files stay on disk.
class LibraryDeletionJob < ApplicationJob
  queue_as :default
  # Never beside a scan of the same library, which would import the remaining files again.
  limits_concurrency to: 1, key: ->(library) { library.id }, group: "library_files"

  # Asked twice: the library is already gone.
  discard_on ActiveJob::DeserializationError

  def perform(library) = library.destroy_with_books!
end
