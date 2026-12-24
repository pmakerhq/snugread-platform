FactoryBot.define do
  factory :highlight_return do
    annotation
    shown_on { Date.current }
  end
end
