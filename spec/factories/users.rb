# == Schema Information
#
# Table name: users
#
#  id                     :integer          not null, primary key
#  disabled_at            :datetime
#  email_address          :string           not null
#  expires_at             :datetime
#  highlights_returned_on :date
#  locale                 :string
#  magic_link_consumed_at :datetime
#  name                   :string(40)
#  onboarded_at           :datetime
#  password_digest        :string           not null
#  reader_settings        :json             not null
#  role                   :string           default("member"), not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#
# Indexes
#
#  index_users_on_email_address  (email_address) UNIQUE
#
FactoryBot.define do
  factory :user do
    sequence(:email_address) { |n| "user#{n}@example.com" }
    password { "correct horse battery" }
    role { :member }
    onboarded_at { Time.current }

    trait :admin do
      role { :admin }
    end

    trait :named do
      sequence(:name) { |n| "Reader #{n}" }
    end

    trait :not_onboarded do
      onboarded_at { nil }
    end

    trait :disabled do
      disabled_at { Time.current }
    end
  end
end
