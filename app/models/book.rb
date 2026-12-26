# A book file inside a library. Rows are never destroyed by the scanner: a vanished file is
# marked missing so reading progress and other user data survive a move or a remount.
# == Schema Information
#
# Table name: books
#
#  id                        :integer          not null, primary key
#  activity                  :string
#  ai_suggestion             :json
#  analyzed_at               :datetime
#  checksum                  :string(64)       not null
#  description               :text
#  duplicate_key             :string
#  enriched_at               :datetime
#  error_message             :text
#  estimated_reading_minutes :integer
#  file_mtime                :datetime         not null
#  file_size                 :bigint           not null
#  format                    :string           not null
#  identified_at             :datetime
#  image_only                :boolean          default(FALSE), not null
#  isbn                      :string
#  language                  :string
#  locked_fields             :json             not null
#  metadata_sources          :json             not null
#  page_count                :integer
#  published_on              :date
#  publisher                 :string
#  relative_path             :string           not null
#  removed_at                :datetime
#  search_indexed_at         :datetime
#  series_position           :decimal(8, 2)
#  sort_title                :string
#  status                    :string           default("pending"), not null
#  title                     :string
#  verified_at               :datetime
#  word_count                :integer
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  library_id                :integer          not null
#  series_id                 :integer
#
# Indexes
#
#  index_books_on_checksum                       (checksum)
#  index_books_on_duplicate_key                  (duplicate_key)
#  index_books_on_estimated_reading_minutes      (estimated_reading_minutes)
#  index_books_on_isbn                           (isbn)
#  index_books_on_library_and_title_order        (library_id, removed_at, lower(sort_title), id)
#  index_books_on_library_id                     (library_id)
#  index_books_on_library_id_and_created_at      (library_id,created_at)
#  index_books_on_library_id_and_relative_path   (library_id,relative_path) UNIQUE
#  index_books_on_series_id                      (series_id)
#  index_books_on_series_id_and_series_position  (series_id,series_position)
#  index_books_on_status                         (status)
#  index_books_on_status_and_library_id          (status,library_id)
#  index_books_on_title_order                    (removed_at, lower(sort_title), id)
#  index_books_on_updated_at_and_id              (updated_at,id)
#
# Foreign Keys
#
#  library_id  (library_id => libraries.id)
#  series_id   (series_id => series.id)
#
class Book < ApplicationRecord
  include BookMetadata
  include Syncable
  self.sync_owner = :library_id

  belongs_to :library
  belongs_to :series, optional: true
  has_many :book_authors, -> { order(:position) }, dependent: :destroy
  has_many :authors, through: :book_authors
  has_many :book_tags, dependent: :destroy
  has_many :reading_progresses, dependent: :destroy
  has_many :comic_pages, -> { order(:position) }, dependent: :delete_all
  has_many :sections, -> { order(:position) }, class_name: "BookSection", dependent: :delete_all
  has_many :bookmarks, dependent: :destroy
  has_many :reading_sessions, dependent: :destroy
  has_many :tags, through: :book_tags
  has_many :collection_books, dependent: :destroy
  has_many :file_backups, dependent: :nullify
  has_many :epub_repairs, dependent: :destroy
  has_many :reading_list_items, dependent: :destroy
  has_many :read_statuses, dependent: :destroy
  has_many :annotations, dependent: :destroy
  has_one :readable_file, dependent: :delete
  has_one :audiobook, dependent: :nullify
  has_many :book_digests, dependent: :delete_all
  has_many :assistant_requests, dependent: :delete_all
  has_many :recaps, dependent: :delete_all
  has_one :meaning, class_name: "BookMeaning", dependent: :destroy
  has_many :book_changes, -> { order(created_at: :desc, id: :desc) }, dependent: :delete_all

  # Covers live on the disposable `images` service, regenerable from the book file.
  has_one_attached :cover do |attachable|
    # Grid cards use thumb (1x) and medium (2x): generated when the cover is attached, not on first view.
    attachable.variant :thumb, resize_to_limit: [ 200, 300 ], format: :webp, preprocessed: true
    attachable.variant :medium, resize_to_limit: [ 400, 600 ], format: :webp, preprocessed: true
    attachable.variant :large, resize_to_limit: [ 640, 960 ], format: :webp
  end

  enum :format, { epub: "epub", pdf: "pdf", cbz: "cbz", cbr: "cbr", mobi: "mobi", azw3: "azw3" }, prefix: true, validate: true
  enum :status, { pending: "pending", ready: "ready", failed: "failed", missing: "missing" }, validate: true

  CONTENT_TYPES = { "epub" => "application/epub+zip", "pdf" => "application/pdf", "cbz" => "application/vnd.comicbook+zip",
                    "cbr" => "application/vnd.comicbook-rar", "mobi" => "application/x-mobipocket-ebook",
                    "azw3" => "application/vnd.amazon.ebook" }.freeze

  # Formats native clients cannot open, and what ReadableFile converts them to.
  READABLE_FORMATS = { "cbr" => "cbz", "mobi" => "epub", "azw3" => "epub" }.freeze

  # What open pages show: the pill, the title and authors lines, the cover.
  LIVE_COLUMNS = %w[ status activity title removed_at analyzed_at ].freeze
  # Steps of the background work, shown in the status pill; nil when nothing runs.
  ACTIVITIES = %w[ analyzing extracting_cover enriching organizing repairing ].freeze
  PDF_MALFORMED = "extractors.errors.pdf_malformed".freeze

  ENRICHMENT_SOURCES = %w[ open_library google_books bnf ].freeze
  # How an ISBN was identified (Identification, Enrichment::CoverMatch): the source of the isbn field.
  IDENTIFICATION_SOURCES = %w[ isbn_text isbn_barcode ocr cover_match ].freeze
  # Values a catalogue, the file's own ISBN or an admin vouches for (Books::Verification).
  CONFIRMED_SOURCES = (ENRICHMENT_SOURCES + IDENTIFICATION_SOURCES + %w[ user ]).freeze
  # A title or authors from these sources, or none at all, needs a look (the "Needs review" filter).
  GUESSED_SOURCES = [ nil, "path", "ai" ].freeze

  SORTS = {
    # lower() orders like COLLATE NOCASE (ASCII only, both) and matches the index_books_on_*title_order indexes.
    "title" => "lower(books.sort_title), books.id",
    "added" => "books.created_at DESC, books.id DESC",
    # Name of the first author by position; books without author last.
    "author" => "COALESCE((SELECT authors.sort_name FROM book_authors JOIN authors ON authors.id = book_authors.author_id " \
                "WHERE book_authors.book_id = books.id ORDER BY book_authors.position LIMIT 1), '~') COLLATE NOCASE, books.sort_title, books.id"
  }.freeze

  scope :present, -> { where.not(status: "missing") }
  scope :browsable, -> { ready.where(removed_at: nil) }
  scope :comics, -> { where(format: %w[ cbz cbr ]) }
  scope :problem_files, -> { failed.where(removed_at: nil) }
  scope :verified, -> { where.not(verified_at: nil) }
  # The review queue: AI suggestions waiting for an admin.
  scope :awaiting_review, -> { where.not(ai_suggestion: nil).where(removed_at: nil).where.not(status: %w[ failed missing ]) }
  # Same rule as #needs_review?, in SQL (also summed per library by Library.stats).
  NEEDS_REVIEW_SQL = <<~SQL.squish.freeze
    books.ai_suggestion IS NOT NULL
    OR COALESCE(json_extract(books.metadata_sources, '$.title'), '') IN ('', 'path', 'ai')
    OR COALESCE(json_extract(books.metadata_sources, '$.authors'), '') IN ('', 'path', 'ai')
  SQL
  scope :needs_review, -> { where.not(status: "failed").where(NEEDS_REVIEW_SQL) }

  before_save { self.duplicate_key = Books::DuplicateKey.for(self) }
  after_save -> { BookDigest.record(self) }, if: -> { saved_change_to_checksum? || saved_change_to_relative_path? }
  after_update_commit :detect_duplicates_later, if: -> { saved_changes.keys.intersect?(%w[ checksum isbn duplicate_key removed_at ]) }
  after_update_commit :broadcast_library_refresh, if: :saved_change_to_status?
  after_create_commit { Books::LiveUpdates.notify }
  after_update_commit(if: -> { saved_changes.keys.intersect?(LIVE_COLUMNS) }) { Books::LiveUpdates.notify }
  after_destroy_commit { Books::LiveUpdates.notify }
  after_update_commit(if: :saved_change_to_ai_suggestion?) { Attention.changed }
  # Open book pages morph to the new metadata and cover, whoever changed them (a rescan, an edit).
  after_update_commit -> { broadcast_refresh_to([ self, :metadata ]) }, if: -> { saved_change_to_analyzed_at? || saved_change_to_metadata_sources? || saved_change_to_status? }
  after_update_commit :broadcast_problem_file, if: -> { saved_change_to_status? || saved_change_to_removed_at? }

  # What browse pages list: failed, missing and removed books stay out (the scanner owns those states).
  scope :browsable, -> { where(removed_at: nil, status: %w[pending ready]) }
  # Library grids and the book page also list failed books, so a broken file shows its Failed pill.
  scope :listable, -> { where(removed_at: nil, status: %w[pending ready failed]) }
  scope :with_card_data, -> { includes(:library, :series, :authors).with_attached_cover }
  # Everything the API book payload reads. preload, not includes: no join, whatever the relation filters on.
  scope :with_api_data, -> { preload(:series, :tags, :audiobook, book_authors: :author, cover_attachment: :blob) }
  # Whitelisted keys only: the values are static SQL.
  scope :sorted_by, ->(key) { reorder(Arel.sql(SORTS.fetch(key.to_s, SORTS["title"]))) }
  # Books by the user's read status: to_read, reading, read, or none (no row).
  scope :with_read_status, lambda { |user, status|
    joined = joins(sanitize_sql_array([ "LEFT JOIN read_statuses ON read_statuses.book_id = books.id AND read_statuses.user_id = ?", user.id ]))
    status.to_s == "none" ? joined.where(read_statuses: { id: nil }) : joined.where(read_statuses: { status: ReadStatus.statuses.fetch(status.to_s) })
  }
  # Volume order: unnumbered last, fractional positions included.
  scope :in_series_order, -> { reorder(Arel.sql("books.series_position IS NULL, books.series_position, books.sort_title COLLATE NOCASE, books.id")) }
  # Series groups first, alphabetical, volumes in order; standalone books last. One order for the whole
  # result, so the groups stay contiguous across pages.
  scope :grouped_by_series, lambda {
    left_joins(:series).reorder(Arel.sql(
      "series.id IS NULL, series.sort_name COLLATE NOCASE, series.id, " \
      "books.series_position IS NULL, books.series_position, books.sort_title COLLATE NOCASE, books.id"
    ))
  }
  # Reading time buckets in minutes: short < 120, medium 120-360, long > 360.
  SHORT_MINUTES = 120
  LONG_MINUTES = 360

  scope :reading_time_between, ->(min, max) { where(estimated_reading_minutes: min..max) }
  scope :short, -> { where(estimated_reading_minutes: ...SHORT_MINUTES) }
  scope :medium, -> { where(estimated_reading_minutes: SHORT_MINUTES..LONG_MINUTES) }
  scope :long, -> { where(estimated_reading_minutes: (LONG_MINUTES + 1)..) }

  # Also when still unknown, so the backfill fills books whose counts predate this column.
  before_save :compute_reading_time, if: -> { estimated_reading_minutes.nil? || will_save_change_to_page_count? || will_save_change_to_word_count? || will_save_change_to_format? || will_save_change_to_image_only? }

  validates :cover, content_type: %w[ image/jpeg image/png image/webp image/gif ]
  validates :relative_path, :file_size, :file_mtime, :checksum, presence: true
  validates :relative_path, uniqueness: { scope: :library_id }

  LAYOUT_COLUMNS = %w[ title series_id series_position published_on ].freeze

  # Set while metadata extraction fills the book: an analysis alone never reorganizes an external library.
  attr_accessor :analyzing
  # Set by bulk operations: they enqueue the organize jobs of the whole batch at once.
  attr_accessor :defer_organize

  # Set by BookMetadata when a user edit must reach the file; reset once enqueued.
  attr_accessor :write_back_requested

  # Changes that alter what search shows; authors and tags are reindexed by BookMetadata#assign_metadata.
  SEARCH_COLUMNS = %w[ title description series_id status removed_at analyzed_at ].freeze

  after_update_commit :index_later, if: -> { saved_changes.keys.intersect?(SEARCH_COLUMNS) }
  after_destroy_commit { BookSearchEntry.delete_for(id) }
  # A user edit (metadata form, cover upload; the bulk job goes through assign_metadata too) is saved into the EPUB.
  after_update_commit :write_back_later, if: :write_back_requested

  after_update_commit :organize_later, if: -> { !analyzing && !defer_organize && saved_changes.keys.intersect?(LAYOUT_COLUMNS) }

  # Formats the foliate-js reader opens (EPUB, MOBI, AZW3).
  REFLOWABLE_FORMATS = %w[ epub mobi azw3 ].freeze
  LANGUAGES = I18nData.languages("EN").keys.map(&:downcase).freeze
  COVER_TYPES = %w[ image/jpeg image/png image/webp ].freeze

  # Manual edits only (validation context :user_edit), and only for what the edit changed: an
  # extractor value that does not pass (a 3-letter language, say) never blocks an unrelated edit.
  with_options on: :user_edit do
    validates :title, presence: true, if: :will_save_change_to_title?
    validates :language, inclusion: { in: LANGUAGES }, allow_blank: true, if: :will_save_change_to_language?
    validates :series_position, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true, if: :will_save_change_to_series_position?
    validates :cover, content_type: COVER_TYPES, size: { less_than: 10.megabytes }, dimension: { width: { min: 100 }, height: { min: 100 } },
                      if: -> { attachment_changes["cover"].is_a?(ActiveStorage::Attached::Changes::CreateOne) }
    validate :isbn_is_normalized, if: :will_save_change_to_isbn?
    validate :series_position_needs_series, if: -> { will_save_change_to_series_position? || will_save_change_to_series_id? }
    validate :published_on_not_in_future, if: :will_save_change_to_published_on?
  end

  def content_type = CONTENT_TYPES.fetch(format)

  # Format of the file native clients read (ReadableFile): the book's own, or the one it is converted to.
  def readable_format = READABLE_FORMATS.fetch(format, format)

  # "Title - Author.epub", safe on every file system.
  def download_name(extension = format)
    base = [ title.presence || File.basename(relative_path, ".*"), authors.first&.name ].compact.join(" - ")
    "#{base.gsub(%r{[/\\:*?"<>|\p{Cntrl}]}, "_").strip}.#{extension}"
  end

  def reflowable? = format.in?(REFLOWABLE_FORMATS)

  def comic? = format_cbz? || format_cbr?

  # Fields the file should hold: what a user edited, and with "Write corrected metadata into files"
  # on, what a provider found or confirmed (never an unconfirmed AI guess).
  def write_back_fields
    confirmed = Setting.write_corrections? ? metadata_sources.select { |_, source| ENRICHMENT_SOURCES.include?(source) }.keys : []
    locked_fields | confirmed
  end

  # Comic archives and scanned comics saved as PDF (no text layer): read, named and timed like comics.
  def comic_like? = comic? || (format_pdf? && image_only?)

  # Position without a useless ".0": 2 or 1.5.
  def series_position_label = series_position&.to_s("F")&.delete_suffix(".0")

  # What the status pill shows: the running step, else the status.
  def live_state
    return :repairing if activity == "repairing" # a failed book can be repaired
    return :failed if failed?
    return activity.to_sym if activity.present?

    pending? ? :queued : :ready
  end

  # Records the step a job is on without touching updated_at, and tells open pages.
  def track(step)
    update_columns(activity: step&.to_s)
    Books::LiveUpdates.notify
  end

  def browsable? = ready? && removed_at.nil?

  # A failed or missing book has no readable file to move.
  def organizable? = library.writable? && !failed? && !missing?

  # An AI suggestion waits in the review queue, or the title or authors are a guess.
  def needs_review?
    !failed? && (ai_suggestion.present? || %w[ title authors ].any? { GUESSED_SOURCES.include?(metadata_sources[_1].presence) })
  end

  def verified? = verified_at.present?

  # Analyzes a problem file again. Atomic pending switch: a book that is already queued (double click,
  # other tab) is not enqueued twice.
  def retry_analysis
    BookAnalysisJob.perform_later(self) if Book.problem_files.where(id: id).update_all(status: "pending", updated_at: Time.current).positive?
  end

  # Every problem file of the current scope; returns how many. Batches keep memory flat with thousands of rows.
  def self.retry_analyses
    count = 0
    problem_files.in_batches(of: 1000) do |batch|
      books = batch.to_a
      batch.update_all(status: "pending", updated_at: Time.current)
      ActiveJob.perform_all_later(books.map { |book| BookAnalysisJob.new(book) })
      count += books.size
    end
    count
  end

  # True when the file was organized elsewhere, or moved to another library, after this record was loaded.
  def moved? = Book.where(id:).where.not(library_id:, relative_path:).exists?

  # Absolute file path, guaranteed to stay inside the library folder.
  def absolute_path
    root = Pathname(library.path)
    path = Pathname(relative_path)
    raise ArgumentError, "unsafe path: #{relative_path}" if path.absolute? || path.each_filename.include?("..")

    root.join(path).to_s
  end

  # Real path of the file for serving: nil when the book is removed, the file is gone, or it resolves
  # outside the library root (traversal, or a symlink retargeted elsewhere).
  def readable_path
    return if removed_at?

    path = Library.resolve(absolute_path)
    path.to_s if path.file? && Library.inside?(path, Library.resolve(library.path))
  rescue ArgumentError
    nil
  end

  # Arguments for BookLayout.relative_path.
  def layout_attributes
    { format: format, title: title.presence || File.basename(relative_path, ".*"), author: authors.first&.name, series: series&.name,
      series_position: series_position, year: published_on&.year, comic: comic_like? }
  end

  # Readable, translated reason for a failed analysis. error_message holds either an i18n key
  # (raised by the extractors) or free text (scanner or I/O errors), which is never trusted as a key.
  def error_reason
    return if error_message.blank?

    reason = I18n.t(error_key) if error_key
    # A text still holding "%{...}" needs details the key alone cannot give.
    return reason if reason && !reason.include?("%{")

    I18n.t("books.errors.generic")
  end

  # The i18n key held by error_message, nil for free text.
  def error_key = error_message.to_s.strip.then { _1 if _1.start_with?("extractors.errors.") && I18n.exists?(_1) }

  # A PDF whose cross-reference table is broken: imported through Poppler (ready, with the key as
  # a warning) or not at all (failed). PdfRepairJob rewrites it with qpdf.
  def repairable_pdf? = format_pdf? && error_message == PDF_MALFORMED && !missing? && removed_at.nil?

  # The book kept in place of this one when an admin resolved its duplicate group, if any.
  def kept_duplicate
    DuplicateGroup.keys_for(self).filter_map { |kind, key| DuplicateGroup.resolution_kept.where.not(kept_book_id: id).find_by(kind:, match_key: key) }.first&.kept_book
  end

  private
    # Old keys let the job prune the groups this book just left.
    def detect_duplicates_later
      old = Book.new(checksum: checksum_before_last_save, isbn: isbn_before_last_save, duplicate_key: duplicate_key_before_last_save)
      DuplicateDetectionJob.perform_later(id, DuplicateGroup.keys_for(old).map(&:last))
    end

    def index_later = SearchIndexJob.request(id)
    def compute_reading_time
      self.estimated_reading_minutes = Books::ReadingTime.minutes_for(self)
    end

    def write_back_later
      self.write_back_requested = false
      return unless MetadataWriteBackJob.writer(self) && organizable?

      MetadataWriteBackJob.mark(self, "pending")
      MetadataWriteBackJob.perform_later(self)
    end

    def organize_later
      BookOrganizeJob.perform_later(self) if organizable?
    end

    def isbn_is_normalized
      errors.add(:isbn, :invalid) if isbn.present? && Books::Isbn.normalize(isbn) != isbn
    end

    def series_position_needs_series
      errors.add(:series_position, :requires_series) if series_position && series.nil?
    end

    def published_on_not_in_future
      errors.add(:published_on, :in_future) if published_on&.future?
    end

    # Open library pages (the setup import step) follow the analysis; the broadcast is debounced.
    def broadcast_library_refresh
      library.broadcast_refresh_later
    end

    # Keeps open problem file pages current: the row follows a failure and leaves once fixed.
    def broadcast_problem_file
      if problem_file?
        broadcast_replace_to "problem_files", target: ActionView::RecordIdentifier.dom_id(self, :problem), renderable: ProblemFileRowComponent.new(book: self)
      elsif ready? || missing? || removed_at?
        broadcast_remove_to "problem_files", target: ActionView::RecordIdentifier.dom_id(self, :problem)
      end
    end

    def problem_file? = failed? && removed_at.nil?
end
