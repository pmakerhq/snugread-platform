# == Schema Information
#
# Table name: file_backups
#
#  id            :integer          not null, primary key
#  backup_path   :string           not null
#  checksum      :string(64)       not null
#  details       :json             not null
#  file_size     :bigint           not null
#  original_path :string           not null
#  reason        :string           not null
#  restored_at   :datetime
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  book_id       :integer
#
# Indexes
#
#  index_file_backups_on_book_id     (book_id)
#  index_file_backups_on_created_at  (created_at)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => nullify
#
class FileBackup < ApplicationRecord
  belongs_to :book, optional: true

  REASONS = %w[write_back repair removed restore].freeze

  validates :original_path, :backup_path, :checksum, :file_size, presence: true
  validates :reason, inclusion: { in: REASONS }
  validate :backup_path_inside_backup_root

  private

  def backup_path_inside_backup_root
    return if backup_path.blank?

    root = "#{FileBackups.root}#{File::SEPARATOR}"
    errors.add(:backup_path, :invalid) unless backup_path.start_with?(root)
  end
end
