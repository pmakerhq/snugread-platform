# == Schema Information
#
# Table name: highlight_returns
#
#  id            :integer          not null, primary key
#  dismissed_at  :datetime
#  due_on        :date
#  interval_days :integer          default(0), not null
#  shown_on      :date             not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  annotation_id :integer          not null
#
# Indexes
#
#  index_highlight_returns_on_annotation_id  (annotation_id) UNIQUE
#  index_highlight_returns_on_shown_on       (shown_on)
#
# Foreign Keys
#
#  annotation_id  (annotation_id => annotations.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :highlight_return do
    annotation
    shown_on { Date.current }
  end
end
