# One repair attempt on an EPUB (see EpubRepairJob): what was wrong, what was fixed and what
# could not be, plus the backup of the original file.
# == Schema Information
#
# Table name: epub_repairs
#
#  id             :integer          not null, primary key
#  error_message  :text
#  fixes          :json             not null
#  issues_before  :json             not null
#  remaining      :json             not null
#  status         :string           default("pending"), not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  book_id        :integer          not null
#  file_backup_id :integer
#  user_id        :integer
#
# Indexes
#
#  index_epub_repairs_on_book_id_and_created_at  (book_id,created_at)
#  index_epub_repairs_on_file_backup_id          (file_backup_id)
#  index_epub_repairs_on_status                  (status)
#  index_epub_repairs_on_user_id                 (user_id)
#
# Foreign Keys
#
#  book_id         (book_id => books.id)
#  file_backup_id  (file_backup_id => file_backups.id)
#  user_id         (user_id => users.id)
#
class EpubRepair < ApplicationRecord
  STATUSES = %w[ pending repaired nothing_to_fix skipped_read_only failed ].freeze
  ERROR_KEY_PREFIX = "epub_repairs.errors.".freeze

  belongs_to :book
  belongs_to :user, optional: true
  belongs_to :file_backup, optional: true

  enum :status, STATUSES.index_with(&:itself), validate: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  # EPUBs of a library worth a run: not removed, and not already repaired with the file unchanged since.
  def self.unrepaired_books(library)
    repaired_at = repaired.group(:book_id).maximum(:updated_at)
    library.books.present.where(format: "epub", removed_at: nil).reject { |book| (at = repaired_at[book.id]) && book.file_mtime <= at }
  end

  # Repairs every EPUB of a writable library worth a run, one at a time per library; returns how many.
  def self.enqueue_all(library, user)
    books = unrepaired_books(library)
    ActiveJob.perform_all_later(books.map { |book| EpubRepairJob.new(book, user) })
    books.size
  end

  # error_message holds either an i18n key (known failures) or free text, which is never trusted as a key.
  def error_key = error_message.to_s.strip.then { _1 if _1.start_with?(ERROR_KEY_PREFIX) && I18n.exists?(_1) }
  def error_reason = error_key ? I18n.t(error_key) : error_message.presence
end
