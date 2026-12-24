# == Schema Information
#
# Table name: read_statuses
#
#  id          :integer          not null, primary key
#  chosen_at   :datetime
#  finished_at :datetime
#  source      :integer          default("manual"), not null
#  status      :integer          not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  book_id     :integer          not null
#  user_id     :integer          not null
#
# Indexes
#
#  index_read_statuses_on_book_id                            (book_id)
#  index_read_statuses_on_user_id                            (user_id)
#  index_read_statuses_on_user_id_and_book_id                (user_id,book_id) UNIQUE
#  index_read_statuses_on_user_id_and_status_and_updated_at  (user_id,status,updated_at)
#  index_read_statuses_on_user_id_and_updated_at             (user_id,updated_at)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :read_status do
    user
    book
    status { :to_read }
  end
end
