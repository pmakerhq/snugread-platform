FactoryBot.define do
  factory :user do
    sequence(:email_address) { |n| "user#{n}@example.com" }
    password { "correct horse battery" }
    role { :member }

    trait :admin do
      role { :admin }
    end

    trait :disabled do
      disabled_at { Time.current }
    end
  end
end
