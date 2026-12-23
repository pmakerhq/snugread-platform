require "fileutils"

# Removed books wait in the trash before they are gone for good. The file moves into the backup
# area (a FileBackup with reason "removed") and the book row stays, soft-removed like a missing
# file (status missing, removed_at set): restoring brings back its reading progress, bookmarks,
# annotations and collection entries. The daily purge deletes entries older than
# SNUGREAD_TRASH_DAYS (30 by default).
module Trash
  # An action the trash cannot take; the message is shown to the user.
  class Refused < StandardError; end

  module_function

  # Never below one day: an empty or zero value must not purge the trash at once.
  def days = [ ENV["SNUGREAD_TRASH_DAYS"].presence&.to_i || 30, 1 ].max

  # Every removed file not restored yet.
  def all = FileBackup.where(reason: "removed", restored_at: nil)

  # What the trash page lists: files whose book is still removed, or was deleted outright (removals
  # made before the trash existed). A book that came back by itself (the same file added again) is hidden.
  def entries
    scope = all.left_joins(:book)
    scope.where(books: { id: nil }).or(scope.where.not(books: { removed_at: nil }))
  end

  def size = entries.sum(:file_size)

  def title_for(entry) = entry.book&.title.presence || entry.details["title"].presence || File.basename(entry.original_path)

  # Who removed the entries, by user id.
  def removers(entries) = User.where(id: entries.filter_map { it.details["removed_by_id"] }).index_by(&:id)

  # Moves the book's file to the trash. A missing book has no file to keep: its row is deleted.
  # A read-only library keeps its file (the next scan would import it again). A file that is already gone
  # leaves the row, as the next scan would: the reading data comes back with the file.
  def move!(book, by: nil)
    return if book.removed_at? && all.exists?(book_id: book.id)
    return book.destroy! if book.missing?
    raise Refused, I18n.t("trash.errors.read_only") unless book.library.writable?

    path = book.absolute_path
    return book.update!(status: :missing, removed_at: Time.current) unless File.file?(path)

    backup = FileBackups.stash!(path, reason: "removed", details: { book_id: book.id, title: book.title, removed_by_id: by&.id })
    backup.update!(book: book)
    book.update!(status: :missing, removed_at: Time.current)
    backup
  end

  # Moves the file back to its original path, or to the book's layout path with a " (n)" suffix when
  # that one is taken. The book is analyzed again; a file without book is picked up by a scan.
  def restore!(backup)
    source = Pathname(backup.backup_path)
    raise Refused, I18n.t("trash.errors.file_gone") unless source.file?

    book = backup.book
    library = book&.library || Library.all.find { Library.inside?(Pathname(backup.original_path), Pathname(it.path)) }
    raise Refused, I18n.t("trash.errors.no_library") unless library
    raise Refused, I18n.t("trash.errors.read_only") unless library.writable?

    original = book&.relative_path || Pathname(backup.original_path).relative_path_from(Pathname(library.path)).to_s
    relative = free_path(library, book, original)
    target = Pathname(library.path).join(relative)
    raise Refused, I18n.t("trash.errors.no_library") unless Library.inside?(Library.resolve(target.dirname), Library.resolve(library.path))

    FileUtils.mkdir_p(target.dirname)

    move_file(source, target)
    backup.update!(restored_at: Time.current)
    remove_folder(source.dirname)
    if book
      book.update!(relative_path: relative, status: :pending, removed_at: nil, error_message: nil, file_mtime: target.mtime.floor(6))
      BookAnalysisJob.perform_later(book)
    else
      LibraryScanJob.perform_later(library)
    end
    relative
  end

  # Irreversible: the stashed file, its record and the removed book row.
  def delete!(backup)
    FileUtils.rm_f(backup.backup_path)
    remove_folder(Pathname(backup.backup_path).dirname)
    book = backup.book
    backup.destroy!
    book.destroy! if book&.removed_at?
  end

  def purge!
    all.where(created_at: ...days.days.ago).find_each { delete!(it) }
  end

  def free_path(library, book, original)
    return original if free?(library, book, original)

    wanted = book ? BookLayout.relative_path(**book.layout_attributes) : original
    ext = File.extname(wanted)
    (1..).each do |n|
      relative = n == 1 ? wanted : "#{wanted.delete_suffix(ext)} (#{n})#{ext}"
      return relative if free?(library, book, relative)
    end
  end

  def free?(library, book, relative)
    raise Refused, I18n.t("trash.errors.no_library") if Pathname(relative).absolute? || Pathname(relative).each_filename.include?("..")

    !File.exist?(File.join(library.path, relative)) && !library.books.where(relative_path: relative).where.not(id: book&.id).exists?
  end

  def move_file(source, target)
    File.rename(source, target)
  rescue Errno::EXDEV
    FileUtils.cp(source, target, preserve: true)
    File.delete(source)
  end

  # The stash folder of one file, once empty; never anything outside the backup root.
  def remove_folder(dir)
    dir.rmdir if dir.directory? && dir.empty? && Library.inside?(dir, FileBackups.root) && dir != FileBackups.root
  rescue SystemCallError
    nil
  end
end
