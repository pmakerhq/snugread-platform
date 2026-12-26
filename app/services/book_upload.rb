require "digest"
require "fileutils"
require "securerandom"

# Stores one uploaded file in a managed library: validates it by content, rejects exact
# duplicates, writes it at its layout path without ever exposing a partial file to the
# watcher, and queues its analysis. Book files never go through Active Storage.
class BookUpload
  TMP_DIR = ".snugread-tmp".freeze

  Result = Data.define(:status, :message, :book) do
    def created? = status == :created
    def duplicate? = status == :duplicate
  end

  def self.max_size = ENV.fetch("SNUGREAD_MAX_UPLOAD_SIZE", 500.megabytes).to_i

  def initialize(library:, file:)
    @library = library
    @file = file
    @source = file.respond_to?(:tempfile) ? file.tempfile.path : file.path
    @name = File.basename(file.original_filename.to_s.tr("\\", "/"))
  end

  def call
    size = File.size(@source)
    return invalid(:empty) if size.zero?
    return invalid(:too_large, max: ActiveSupport::NumberHelper.number_to_human_size(self.class.max_size)) if size > self.class.max_size

    format = BookFormat.detect(@source)
    return invalid(:unsupported) unless format

    store(format, Digest::SHA256.file(@source).hexdigest, size)
  rescue Errno::ENOSPC
    invalid(:disk_full)
  rescue SystemCallError
    invalid(:not_writable)
  end

  private
    def store(format, checksum, size)
      root = Library.resolve(@library.reload.path)
      staged = stage(root)
      outcome = nil
      # SQLite takes the write lock on entry: two parallel uploads of one file are serialized here.
      Book.transaction do
        raise Errno::ENOENT unless @library.at?(@library.path) # its folder was renamed meanwhile

        existing = Book.where.not(status: "missing").find_by(checksum: checksum)
        next outcome = duplicate(existing) if existing

        restoring = @library.books.missing.find_by(checksum: checksum)
        target = claim(root, staged, format, restoring)
        begin
          outcome = Result.new(:created, I18n.t("uploads.results.created"), save_book(restoring, target, root, format, checksum, size))
        rescue StandardError
          FileUtils.rm_f(target)
          raise
        end
      end
      BookAnalysisJob.perform_later(outcome.book) if outcome.created?
      outcome
    ensure
      File.unlink(staged) if staged && File.exist?(staged)
    end

    # Same filesystem as the library, hidden from the scanner (dot folder).
    def stage(root)
      dir = root.join(TMP_DIR)
      FileUtils.mkdir_p(dir)
      dir.join(SecureRandom.uuid).to_s.tap { |path| link_or_copy(path) }
    end

    # The received file is deleted right after, so a second name for it is enough: nothing to write again.
    # Another disk, or one without hard links, gets a copy.
    def link_or_copy(path)
      File.link(@source, path)
    rescue NotImplementedError, Errno::EXDEV, Errno::EPERM, Errno::EACCES, Errno::ENOTSUP, Errno::EMLINK
      FileUtils.cp(@source, path)
    end

    # Links the staged file to the first free layout path; the link is atomic and never overwrites.
    def claim(root, staged, format, restoring)
      wanted = BookLayout.relative_path(format: format, title: File.basename(@name, ".*"))
      ext = File.extname(wanted)
      (1..).each do |n|
        relative = n == 1 ? wanted : "#{wanted.delete_suffix(ext)} (#{n})#{ext}"
        target = root.join(relative)
        raise Errno::EACCES unless Library.inside?(Library.resolve(target.dirname), root)
        next if @library.books.where(relative_path: relative).where.not(id: restoring&.id).exists?

        FileUtils.mkdir_p(target.dirname)
        begin
          File.link(staged, target)
          return target.to_s
        rescue Errno::EEXIST
          next
        rescue NotImplementedError, Errno::EPERM, Errno::ENOTSUP, Errno::EMLINK
          next if File.exist?(target)

          File.rename(staged, target)
          return target.to_s
        end
      end
    end

    # A missing book with the same content comes back with its identity (progress, shelves).
    def save_book(book, target, root, format, checksum, size)
      attributes = { relative_path: Pathname(target).relative_path_from(root).to_s, format: format, status: "pending", checksum: checksum,
                     file_size: size, file_mtime: File.mtime(target), removed_at: nil, error_message: nil, analyzed_at: nil }
      return book.tap { |restored| restored.update!(attributes) } if book

      @library.books.create!(attributes.merge(title: File.basename(@name, ".*")))
    end

    def duplicate(existing)
      Result.new(:duplicate, I18n.t("uploads.results.duplicate", library: existing.library.name, title: existing.title.presence || File.basename(existing.relative_path)), existing)
    end

    def invalid(reason, **options) = Result.new(:invalid, I18n.t("uploads.results.#{reason}", **options), nil)
end
