# A book file inside a library. Rows are never destroyed by the scanner: a vanished file is
# marked missing so reading progress and other user data survive a move or a remount.
# == Schema Information
#
# Table name: books
#
#  id               :integer          not null, primary key
#  analyzed_at      :datetime
#  checksum         :string(64)       not null
#  description      :text
#  error_message    :text
#  file_mtime       :datetime         not null
#  file_size        :bigint           not null
#  format           :string           not null
#  isbn             :string
#  language         :string
#  locked_fields    :json             not null
#  metadata_sources :json             not null
#  page_count       :integer
#  published_on     :date
#  publisher        :string
#  relative_path    :string           not null
#  removed_at       :datetime
#  series_position  :decimal(8, 2)
#  sort_title       :string
#  status           :string           default("pending"), not null
#  title            :string
#  word_count       :integer
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  library_id       :integer          not null
#  series_id        :integer
#
# Indexes
#
#  index_books_on_checksum                      (checksum)
#  index_books_on_isbn                          (isbn)
#  index_books_on_library_id                    (library_id)
#  index_books_on_library_id_and_relative_path  (library_id,relative_path) UNIQUE
#  index_books_on_series_id                     (series_id)
#  index_books_on_status                        (status)
#  index_books_on_status_and_library_id         (status,library_id)
#  index_books_on_updated_at_and_id             (updated_at,id)
#
# Foreign Keys
#
#  library_id  (library_id => libraries.id)
#  series_id   (series_id => series.id)
#
class Book < ApplicationRecord
  include BookMetadata

  belongs_to :library
  belongs_to :series, optional: true
  has_many :book_authors, -> { order(:position) }, dependent: :destroy
  has_many :authors, through: :book_authors
  has_many :book_tags, dependent: :destroy
  has_many :tags, through: :book_tags

  # Covers live on the disposable `images` service, regenerable from the book file.
  has_one_attached :cover do |attachable|
    attachable.variant :thumb, resize_to_limit: [ 200, 300 ], format: :webp
    attachable.variant :medium, resize_to_limit: [ 400, 600 ], format: :webp
  end

  enum :format, { epub: "epub", pdf: "pdf", cbz: "cbz", cbr: "cbr", mobi: "mobi", azw3: "azw3" }, prefix: true, validate: true
  enum :status, { pending: "pending", ready: "ready", failed: "failed", missing: "missing" }, validate: true

  scope :present, -> { where.not(status: "missing") }
  scope :problem_files, -> { failed.where(removed_at: nil) }

  after_update_commit :broadcast_problem_file, if: -> { saved_change_to_status? || saved_change_to_removed_at? }

  validates :relative_path, :file_size, :file_mtime, :checksum, presence: true
  validates :relative_path, uniqueness: { scope: :library_id }

  LAYOUT_COLUMNS = %w[ title series_position published_on ].freeze

  # Set while metadata extraction fills the book: an analysis alone never reorganizes an external library.
  attr_accessor :analyzing

  after_update_commit :organize_later, if: -> { !analyzing && saved_changes.keys.intersect?(LAYOUT_COLUMNS) }

  # Absolute file path, guaranteed to stay inside the library folder.
  def absolute_path
    root = Pathname(library.path)
    path = Pathname(relative_path)
    raise ArgumentError, "unsafe path: #{relative_path}" if path.absolute? || path.each_filename.include?("..")

    root.join(path).to_s
  end

  # Arguments for BookLayout.relative_path.
  def layout_attributes
    { format: format, title: title.presence || File.basename(relative_path, ".*"), author: authors.first&.name, series: series&.name,
      series_position: series_position, year: published_on&.year }
  end

  # Readable, translated reason for a failed analysis. error_message holds either an i18n key
  # (raised by the extractors) or free text (scanner or I/O errors), which is never trusted as a key.
  def error_reason
    return if error_message.blank?

    key = error_message.strip
    reason = I18n.t(key) if key.start_with?("extractors.errors.") && I18n.exists?(key)
    # A text still holding "%{...}" needs details the key alone cannot give.
    return reason if reason && !reason.include?("%{")

    I18n.t("books.errors.generic")
  end

  private
    def organize_later
      BookOrganizeJob.perform_later(self) if library.writable?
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
