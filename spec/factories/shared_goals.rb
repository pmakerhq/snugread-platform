# == Schema Information
#
# Table name: shared_goals
#
#  id         :integer          not null, primary key
#  page       :integer
#  percentage :decimal(5, 4)    not null
#  title      :string
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_shared_goals_on_book_id              (book_id)
#  index_shared_goals_on_user_id_and_book_id  (user_id,book_id) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :shared_goal do
    user factory: %i[ user named ]
    book { association :book, status: "ready" }
    percentage { 0.5 }

    after(:create) { |goal| goal.join!(goal.user) }
  end
end
