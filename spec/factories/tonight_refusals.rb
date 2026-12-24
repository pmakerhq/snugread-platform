# == Schema Information
#
# Table name: tonight_refusals
#
#  id         :integer          not null, primary key
#  expires_at :datetime         not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_tonight_refusals_on_book_id              (book_id)
#  index_tonight_refusals_on_user_id_and_book_id  (user_id,book_id) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :tonight_refusal do
    user
    book
    expires_at { 12.hours.from_now }
  end
end
