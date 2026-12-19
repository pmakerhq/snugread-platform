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
FactoryBot.define do
  factory :epub_repair do
    book
    status { "pending" }
  end
end
