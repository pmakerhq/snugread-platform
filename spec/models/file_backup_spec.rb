require "rails_helper"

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
