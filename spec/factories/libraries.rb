FactoryBot.define do
  factory :library do
    sequence(:name) { |n| "Library #{n}" }
    kind { :managed }
  end
end
