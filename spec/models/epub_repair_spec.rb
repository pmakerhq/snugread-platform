require "rails_helper"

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
RSpec.describe EpubRepair do
  it "starts pending and only accepts known statuses" do
    repair = create(:epub_repair)

    expect(repair).to be_pending
    expect(build(:epub_repair, status: "bogus")).not_to be_valid
  end

  it "belongs to a book and survives the removal of the requesting user" do
    expect(build(:epub_repair, user: nil)).to be_valid
  end

  it "trusts only known i18n keys as error reasons" do
    expect(build(:epub_repair, error_message: "epub_repairs.errors.protected").error_reason).to eq("This file is protected and was never modified.")
    expect(build(:epub_repair, error_message: "epub_repairs.errors.nope").error_key).to be_nil
    expect(build(:epub_repair, error_message: "RuntimeError: boom").error_reason).to eq("RuntimeError: boom")
  end

  it "is removed with its book, and the book's backups are only detached" do
    book = create(:book)
    create(:epub_repair, book: book)
    backup = FileBackup.create!(original_path: "/x.epub", backup_path: "#{FileBackups.root}/x.epub", checksum: "a" * 64, file_size: 1, reason: "repair", book: book)

    book.destroy!

    expect(described_class.count).to eq(0)
    expect(backup.reload.book_id).to be_nil
  end
end
