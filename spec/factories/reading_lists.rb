# == Schema Information
#
# Table name: reading_lists
#
#  id                       :integer          not null, primary key
#  description              :text
#  name                     :string(100)      not null
#  reading_list_items_count :integer          default(0), not null
#  uuid                     :string(36)
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  user_id                  :integer          not null
#
# Indexes
#
#  index_reading_lists_on_user_id                 (user_id)
#  index_reading_lists_on_user_id_and_name        (user_id,name) UNIQUE
#  index_reading_lists_on_user_id_and_updated_at  (user_id,updated_at)
#  index_reading_lists_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :reading_list do
    user
    sequence(:name) { |n| "Reading list #{n}" }
  end
end
