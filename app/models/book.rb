# A book file inside a library. Rows are never destroyed by the scanner: a vanished file is
# marked missing so reading progress and other user data survive a move or a remount.
class Book < ApplicationRecord
  belongs_to :library

  enum :format, { epub: "epub", pdf: "pdf", cbz: "cbz", cbr: "cbr", mobi: "mobi", azw3: "azw3" }, prefix: true, validate: true
  enum :status, { pending: "pending", ready: "ready", failed: "failed", missing: "missing" }, validate: true

  scope :present, -> { where.not(status: "missing") }

  validates :relative_path, :file_size, :file_mtime, :checksum, presence: true
  validates :relative_path, uniqueness: { scope: :library_id }

  # Absolute file path, guaranteed to stay inside the library folder.
  def absolute_path
    root = Pathname(library.path)
    path = Pathname(relative_path)
    raise ArgumentError, "unsafe path: #{relative_path}" if path.absolute? || path.each_filename.include?("..")

    root.join(path).to_s
  end
end
