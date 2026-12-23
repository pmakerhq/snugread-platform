# == Schema Information
#
# Table name: collections
#
#  id                     :integer          not null, primary key
#  collection_books_count :integer          default(0), not null
#  description            :text
#  name                   :string(100)      not null
#  uuid                   :string(36)
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  user_id                :integer          not null
#
# Indexes
#
#  index_collections_on_user_id                 (user_id)
#  index_collections_on_user_id_and_name        (user_id,name) UNIQUE
#  index_collections_on_user_id_and_updated_at  (user_id,updated_at)
#  index_collections_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :collection do
    user
    sequence(:name) { |n| "Collection #{n}" }
  end
end
