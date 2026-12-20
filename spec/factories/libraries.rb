# == Schema Information
#
# Table name: libraries
#
#  id              :integer          not null, primary key
#  kind            :string           not null
#  last_scanned_at :datetime
#  name            :string           not null
#  path            :string           not null
#  setup_step      :string
#  slug            :string           not null
#  writable        :boolean          default(FALSE), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_libraries_on_path  (path) UNIQUE
#  index_libraries_on_slug  (slug) UNIQUE
#
FactoryBot.define do
  factory :library do
    sequence(:name) { |n| "Library #{n}" }
    kind { :managed }
  end
end
