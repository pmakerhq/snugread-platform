FactoryBot.define do
  factory :koreader_position do
    user
    sequence(:document) { |n| format("%032x", n) }
    progress { "/body/DocFragment[2]/body/p[1]/text().0" }
    percentage { 0.25 }
    device { "Kitchen" }
    sequence(:device_id) { |n| format("%032X", n) }
  end
end
