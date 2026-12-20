# Moves a book's file to the path BookLayout builds from its metadata. Only writable libraries
# are touched, and a file is never overwritten: a taken target gets a " (n)" suffix.
class BookOrganizeJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(book) { book.library_id }, group: "library_files"

  retry_on Errno::EBUSY, wait: :polynomially_longer, attempts: 3
  discard_on(Errno::ENOENT, ActiveJob::DeserializationError) { |_job, error| Rails.logger.warn("BookOrganizeJob: #{error.message}") }

  class UnsafePath < StandardError; end

  def perform(book)
    # A failed book keeps its path: its metadata was never read, "Unknown Author" would be a guess.
    return unless book.organizable? && book.title.present?

    wanted = BookLayout.relative_path(**book.layout_attributes)
    return if already_there?(book.relative_path, wanted)

    book.track(:organizing)

    root = Library.resolve(book.library.path)
    source = book.absolute_path
    raise Errno::ENOENT, source unless File.file?(source)

    target = claim_target(book, root, wanted)
    return unless target

    begin
      book.update!(relative_path: target.relative_path_from(root).to_s, file_mtime: File.mtime(target))
    rescue StandardError
      File.rename(target, source)
      raise
    end
    remove_empty_directories(File.dirname(source), root)
  ensure
    book.track(nil) if book.activity.present?
  end

  private
    # Same path, or the wanted path plus a collision suffix chosen earlier.
    def already_there?(current, wanted)
      ext = File.extname(wanted)
      current == wanted || current.match?(/\A#{Regexp.escape(wanted.delete_suffix(ext))} \(\d+\)#{Regexp.escape(ext)}\z/)
    end

    # Moves the file to the first free candidate and returns its absolute Pathname.
    def claim_target(book, root, wanted)
      source = Pathname(book.absolute_path)
      ext = File.extname(wanted)
      (1..).each do |n|
        relative = n == 1 ? wanted : "#{wanted.delete_suffix(ext)} (#{n})#{ext}"
        target = root.join(relative)
        raise UnsafePath, relative unless Library.inside?(Library.resolve(target.dirname), root)
        next if book.library.books.where(relative_path: relative).where.not(id: book.id).exists?

        FileUtils.mkdir_p(target.dirname)
        return target if move(source, target)
      end
    end

    # True when the file was moved; false when the target is taken by another file.
    def move(source, target)
      if File.exist?(target)
        return false unless File.identical?(source, target) && source.basename != target.basename

        temp = source.dirname.join(".#{SecureRandom.hex(6)}.tmp") # case-only rename on a case-insensitive filesystem
        File.rename(source, temp)
        File.rename(temp, target)
        return true
      end

      begin
        File.link(source, target)
        File.unlink(source)
      rescue Errno::EEXIST
        return false
      rescue NotImplementedError, Errno::EPERM, Errno::ENOTSUP, Errno::EMLINK, Errno::EXDEV
        return false if File.exist?(target)

        File.rename(source, target)
      end
      true
    end

    def remove_empty_directories(dir, root)
      dir = Pathname(dir)
      while Library.inside?(dir, root) && dir != root && dir.directory? && dir.empty?
        dir.rmdir
        dir = dir.parent
      end
    rescue SystemCallError
      nil
    end
end
