require "find"
require "digest"

# Keeps the books table aligned with the files of one library: new files become books, changed
# files are re-analyzed, moved files keep their identity, vanished files are marked missing.
class LibraryScanJob < ApplicationJob
  queue_as :analysis
  limits_concurrency to: 1, key: ->(library) { library.id }, group: "library_files", on_conflict: :discard

  class UnreadableLibrary < StandardError; end

  SKIPPED_NAMES = %w[ @eaDir #recycle ].freeze
  SETTLE_SECONDS = 10
  BATCH_SIZE = 1000
  STALLED_AFTER = 10.minutes
  NO_CHECKSUM = "0" * 64

  def perform(library)
    @library = library
    @root = library.path
    raise UnreadableLibrary, "Library folder is missing or unreadable: #{@root}" unless File.directory?(@root) && File.readable?(@root)

    @existing = library.books.pluck(:id, :relative_path, :file_size, :file_mtime, :status).to_h { |id, *rest| [ rest.first, [ id, *rest.drop(1) ] ] }
    @claimed = Set.new
    @seen = Set.new
    @new_rows = []
    @fresh = []
    @settling = false
    @audio = []

    walk { |relative, stat| scan_file(relative, stat) }
    resolve_fresh
    flush_new_rows
    mark_missing
    Audiobooks::Scan.new(library, @audio, mounted: @seen.any? || @audio.any?).call
    resume_stalled
    library.update_columns(last_scanned_at: Time.current)
    library.broadcast_refresh_later # update_columns skips callbacks; open admin pages refresh
    self.class.set(wait: 30.seconds).perform_later(library) if @settling
  end

  private
    def walk
      Find.find(@root) do |path|
        name = File.basename(path)
        next if path == @root

        if name.start_with?(".") || SKIPPED_NAMES.include?(name)
          Find.prune
        elsif File.symlink?(path)
          real = File.realpath(path) rescue next
          next unless Library.inside?(Pathname(real), Pathname(@root)) && File.file?(real)
          yield path.delete_prefix("#{@root}/"), File.stat(real) if BookFormat.book_extension?(path)
          scan_audio(path, File.stat(real)) if Audiobooks::Scan.audio?(path)
        elsif File.file?(path) && BookFormat.book_extension?(path)
          yield path.delete_prefix("#{@root}/"), File.lstat(path)
        elsif Audiobooks::Scan.audio?(path) && File.file?(path)
          scan_audio(path, File.lstat(path))
        end
      end
    end

    def scan_audio(path, stat)
      @settling = true if stat.mtime > SETTLE_SECONDS.seconds.ago # scanned again: an audiobook still being copied changes
      @audio << [ path.delete_prefix("#{@root}/"), stat ]
    end

    def scan_file(relative, stat)
      @seen << relative
      if stat.mtime > SETTLE_SECONDS.seconds.ago # still being copied
        @settling = true
        return
      end

      mtime = stat.mtime.floor(6)
      id, size, old_mtime, status = @existing[relative]
      return if id && size == stat.size && old_mtime == mtime && status != "missing"

      path = File.join(@root, relative)
      id ? rescan(id, path, stat, mtime) : @fresh << [ relative, file_attributes(path, stat, mtime) ]
    end

    def rescan(id, path, stat, mtime)
      book = Book.find(id)
      attrs = file_attributes(path, stat, mtime)
      return book.update!(attrs.except(:error).merge(failure(attrs))) if attrs[:error]

      if attrs[:checksum] == book.checksum && !book.missing?
        book.update!(file_size: stat.size, file_mtime: mtime)
      else
        book.update!(attrs.except(:error).merge(status: :pending, error_message: nil, removed_at: nil))
        BookAnalysisJob.perform_later(book)
      end
    end

    # Moves are resolved once the whole walk is done, so "not seen in this walk" is reliable.
    def resolve_fresh
      @fresh.each do |relative, attrs|
        moved = !attrs[:error] && find_moved(attrs[:checksum])
        if moved
          @claimed << moved.id
          moved.update!(attrs.except(:error).merge(library: @library, relative_path: relative, status: :pending,
                                                   error_message: nil, removed_at: nil))
          BookAnalysisJob.perform_later(moved)
        else
          @new_rows << attrs.merge(failure(attrs)).merge(library_id: @library.id, relative_path: relative,
                                                         title: File.basename(relative, ".*"))
          flush_new_rows if @new_rows.size >= BATCH_SIZE
        end
      end
    end

    # Size, mtime, checksum and format. An unreadable or unrecognized file yields an :error.
    def file_attributes(path, stat, mtime)
      attrs = { file_size: stat.size, file_mtime: mtime, checksum: NO_CHECKSUM, format: BookFormat.from_extension(path) }
      return attrs.merge(error: "empty") if stat.size.zero?

      attrs[:checksum] = Digest::SHA256.file(path).hexdigest
      detected = BookFormat.detect(path)
      detected ? attrs.merge(format: detected) : attrs.merge(error: "unrecognized")
    rescue SystemCallError, IOError => e
      attrs.merge(error: "unreadable: #{e.message}")
    end

    def failure(attrs)
      return {} unless attrs[:error]

      message = case attrs[:error]
      when "empty" then I18n.t("books.errors.empty")
      when "unrecognized" then I18n.t("books.errors.unrecognized")
      else I18n.t("books.errors.unreadable", reason: attrs[:error].delete_prefix("unreadable: "))
      end
      { status: :failed, error_message: message }
    end

    # A book whose file vanished (marked missing, or not seen in this walk) with the same content.
    def find_moved(checksum)
      Book.where(checksum: checksum).where.not(id: @claimed.to_a).order(updated_at: :desc).find do |book|
        book.missing? || (book.library_id == @library.id ? !@seen.include?(book.relative_path) : !File.exist?(book.absolute_path))
      end
    end

    def flush_new_rows
      return if @new_rows.empty?

      rows = @new_rows.map { |attrs| { status: "pending", error_message: nil }.merge(attrs.except(:error)) }
      @new_rows = []
      ids = Book.insert_all(rows, returning: %w[ id status ]).rows
      pending = Book.where(id: ids.select { |_, status| status == "pending" }.map(&:first))
      ActiveJob.perform_all_later(pending.map { |book| BookAnalysisJob.new(book) })
      Books::LiveUpdates.notify # insert_all skips callbacks
    end

    def mark_missing
      gone = @existing.filter_map { |path, (id, _, _, status)| id if status != "missing" && !@seen.include?(path) && @claimed.exclude?(id) }
      return if gone.empty?

      if @seen.empty?
        Rails.logger.warn("LibraryScanJob: #{@root} has no book files but #{gone.size} books exist, treating the mount as unavailable")
        return
      end
      # Not the books moved to another library during the walk.
      @library.books.where(id: gone).update_all(status: "missing", removed_at: Time.current, updated_at: Time.current)
      Books::LiveUpdates.notify
    end

    # A book stays pending when its analysis used up its retries or its worker was killed, and its
    # unchanged file is skipped above: analyze it again unless a job still waits or runs for it.
    def resume_stalled
      return unless BackgroundJob.available?

      stalled = @library.books.pending.where(removed_at: nil, updated_at: ...STALLED_AFTER.ago).select { @seen.include?(_1.relative_path) }
      return if stalled.empty?

      jobs = SolidQueue::Job.where(class_name: "BookAnalysisJob", finished_at: nil).includes(:failed_execution)
                            .group_by { _1.arguments["arguments"].first["_aj_globalid"] }
      stalled.each do |book|
        failed, live = jobs.fetch(book.to_global_id.to_s, []).partition(&:failed?)
        next if live.any?

        BookAnalysisJob.perform_later(book)
        failed.each(&:discard)
      end
    end
end
