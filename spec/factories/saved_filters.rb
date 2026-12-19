# == Schema Information
#
# Table name: saved_filters
#
#  id         :integer          not null, primary key
#  name       :string(100)      not null
#  params     :json             not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_saved_filters_on_user_id           (user_id)
#  index_saved_filters_on_user_id_and_name  (user_id,name) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :saved_filter do
    user
    sequence(:name) { |n| "Saved filter #{n}" }
    params { {} }
  end
end
