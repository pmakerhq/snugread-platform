# What a browser needs to keep books for offline reading, and to know later that a kept copy is out of date
# (docs/decisions/0006-offline-reading.md). Books the server cannot open any more are left out.
class KeptBooks
  ASSETS = %w[ application.css application.js reader.js pdf_reader.js pdf_reader.css comic_reader.js pdf.worker.min.js ].freeze
  TEMPLATES = "{app/{views,components}/**/*.{rb,erb},config/locales/*.yml}".freeze

  # Changes when the pages kept by the browser must be fetched again: new version of the app, language, display settings.
  def self.page_stamp(user)
    digest I18n.locale, user.reader_settings, templates, ASSETS.map { ActionController::Base.helpers.asset_path(_1) }
  end

  # The files do not change while the app runs; in development this class is loaded again when they do.
  def self.templates = @templates ||= digest(Rails.root.glob(TEMPLATES).sort.map { _1.file? && Digest::SHA256.file(_1).hexdigest })

  def self.digest(*parts) = Digest::SHA256.hexdigest(parts.to_json).first(16)

  def self.title_of(book) = book.title.presence || File.basename(book.relative_path, ".*")

  Copy = Data.define(:book, :file, :stamp, :progress, :next_volume) do
    delegate :id, :format, to: :book

    # Names the bytes: a new version is downloaded next to the old one, never mixed with it.
    def version = KeptBooks.digest(book.checksum, size, file.mtime.to_i)
    def size = file.size
    def title = KeptBooks.title_of(book)
  end

  def initialize(user, ids)
    @user = user
    @books = Book.browsable.with_card_data.where(id: ids).to_a
  end

  def copies
    @books.filter_map do |book|
      file = stat(book)
      Copy.new(book:, file:, stamp: stamp(book), progress: progresses[book.id], next_volume: next_volumes[book.id]) if file
    end
  end

  private
    # Nil when the file is not there, or leaves at this very moment.
    def stat(book)
      book.readable_path&.then { File.stat(_1) }
    rescue Errno::ENOENT
      nil
    end

    def book_ids = @books.map(&:id)

    def progresses = @progresses ||= @user.reading_progresses.where(book_id: book_ids).index_by(&:book_id)

    # The reader page holds the bookmarks; the highlights and the layout of a comic are kept next to it.
    def stamp(book)
      self.class.digest(page_stamp, book.updated_at.to_f, notes.map { _1[book.id] }, comic_settings_of(book))
    end

    def comic_settings_of(book)
      @comic_settings ||= @user.comic_settings.pluck(:book_id, :series_id, :updated_at)
      @comic_settings.select { |book_id, series_id| book_id == book.id || (series_id && series_id == book.series_id) }.map { _1.last.to_f }
    end

    def page_stamp = @page_stamp ||= self.class.page_stamp(@user)

    def notes
      @notes ||= [ @user.bookmarks, @user.annotations ].map do |records|
        records.where(book_id: book_ids).group(:book_id).pluck(:book_id, Arel.sql("MAX(updated_at)"), Arel.sql("COUNT(*)")).to_h { |id, *state| [ id, state ] }
      end
    end

    # { book id => the volume to read next }: the first later one in the series that the user has not read.
    def next_volumes
      @next_volumes ||= begin
        volumes = Book.browsable.where(series_id: @books.filter_map(&:series_id)).where.not(series_position: nil)
                      .where.not(id: @user.read_statuses.read.select(:book_id)).in_series_order.preload(:authors).group_by(&:series_id)
        @books.select(&:series_position).to_h do |book|
          [ book.id, volumes[book.series_id]&.find { _1.series_position > book.series_position } ]
        end
      end
    end
end
