require "rails_helper"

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
RSpec.describe FileBackup, :backup_root, type: :model do
  subject(:backup) do
    described_class.new(original_path: "/lib/a.epub", backup_path: backup_root.join("files/a.epub").to_s,
                        checksum: "a" * 64, file_size: 1, reason: "write_back")
  end

  it { is_expected.to be_valid }
  it { is_expected.to validate_presence_of(:original_path) }
  it { is_expected.to validate_presence_of(:checksum) }
  it { is_expected.to validate_inclusion_of(:reason).in_array(%w[write_back repair removed]) }

  it "rejects a backup path outside the backup root" do
    backup.backup_path = "/elsewhere/a.epub"
    expect(backup).not_to be_valid
  end
end
