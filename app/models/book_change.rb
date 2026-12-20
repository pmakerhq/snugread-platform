# One metadata change of a book: the field, its value before and after (as shown to people), the
# source that wrote it, and the file backup taken before the change was written into the file.
# == Schema Information
#
# Table name: book_changes
#
#  id             :integer          not null, primary key
#  field          :string           not null
#  new_value      :text
#  old_value      :text
#  source         :string           not null
#  created_at     :datetime         not null
#  book_id        :integer          not null
#  file_backup_id :integer
#
# Indexes
#
#  index_book_changes_on_book_id_and_created_at  (book_id,created_at)
#  index_book_changes_on_file_backup_id          (file_backup_id)
#
# Foreign Keys
#
#  book_id         (book_id => books.id) ON DELETE => cascade
#  file_backup_id  (file_backup_id => file_backups.id) ON DELETE => nullify
#
class BookChange < ApplicationRecord
  belongs_to :book
  belongs_to :file_backup, optional: true

  # Fields worth a history line; covers, sort titles and page counts are not.
  FIELDS = %w[ title authors series series_position language publisher published_on isbn description tags ].freeze

  validates :field, inclusion: { in: FIELDS }
  validates :source, presence: true
end
