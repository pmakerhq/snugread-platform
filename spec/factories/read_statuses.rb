FactoryBot.define do
  factory :read_status do
    user
    book
    status { :to_read }
  end
end
