# Renames the folder of a managed library after its name (Library#rename_folder!).
class LibraryFolderJob < ApplicationJob
  queue_as :requested
  # Never beside a scan or a job that writes into the files of this library: they hold paths in the old folder.
  limits_concurrency to: 1, key: ->(library) { library.id }, group: "library_files"

  retry_on Errno::EBUSY, wait: :polynomially_longer, attempts: 3
  discard_on ActiveJob::DeserializationError

  def perform(library) = library.rename_folder!
end
