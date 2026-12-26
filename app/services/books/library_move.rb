require "fileutils"
require "securerandom"

module Books
  # Moves a book and its file to another writable library. The row stays the same, so reading progress, annotations
  # and shelves follow. The file gets its new name first, then the row changes, and the old name goes last: a failure
  # at any step leaves the book readable. A file is never overwritten: a taken path gets a " (n)" suffix.
  module LibraryMove
    class Refused < StandardError; end

    module_function

    def call(book, library)
      return if book.library_id == library.id

      refuse(:missing) if book.missing? || book.removed_at?
      refuse(:source_read_only) unless book.library.writable?
      refuse(:target_read_only) unless library.writable?
      refuse(:busy) if book.activity.present?

      from = book.library
      source = Pathname(book.absolute_path)
      refuse(:missing) unless source.file?
      root = Library.resolve(library.path)
      refuse(:folder_gone) unless root.directory?

      target = claim(source, root, library, book.relative_path)
      begin
        Book.transaction do
          # Renamed, or the file organized, while it was copied.
          refuse(:busy) if book.moved? || !from.at?(from.path) || !library.at?(library.path)
          book.update!(library:, relative_path: target.relative_path_from(root).to_s, file_mtime: target.mtime.floor(6))
        end
      rescue StandardError
        FileUtils.rm_f(target)
        raise
      end
      File.delete(source)
      from.remove_empty_directories(source.dirname)
    end

    def refuse(reason) = raise(Refused, I18n.t("bulk_operations.errors.move.#{reason}"))

    # Gives the file a second name at the first free path of the library, and returns that path.
    def claim(source, root, library, wanted)
      ext = File.extname(wanted)
      (1..).each do |n|
        relative = n == 1 ? wanted : "#{wanted.delete_suffix(ext)} (#{n})#{ext}"
        target = root.join(relative)
        refuse(:folder_gone) unless Library.inside?(Library.resolve(target.dirname), root)
        next if File.exist?(target) || library.books.where(relative_path: relative).exists?

        FileUtils.mkdir_p(target.dirname)
        return target if link_or_copy(source, target)
      end
    end

    # False when another file took the path meanwhile.
    def link_or_copy(source, target)
      File.link(source, target)
      true
    rescue Errno::EEXIST
      false
    rescue NotImplementedError, Errno::EXDEV, Errno::EPERM, Errno::EACCES, Errno::ENOTSUP, Errno::EMLINK
      copy(source, target)
    end

    # Another disk, or one without hard links. The dot file is hidden from the scanner until the copy is checked.
    def copy(source, target)
      temp = target.dirname.join(".#{SecureRandom.hex(6)}.snugread-tmp")
      FileUtils.cp(source, temp, preserve: true)
      raise FileBackups::Error, "copy verification failed for #{source}" unless FileBackups.sha256(temp) == FileBackups.sha256(source)
      return false if File.exist?(target)

      File.rename(temp, target)
      true
    ensure
      FileUtils.rm_f(temp) if temp
    end
  end
end
