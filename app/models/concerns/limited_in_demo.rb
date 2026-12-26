# What the visitors of a demo can create without end (Demo): only so much of each kind.
module LimitedInDemo
  extend ActiveSupport::Concern

  MAX = 200

  included do
    validate on: :create, if: -> { Demo.enabled? } do
      errors.add(:base, :demo_full, count: MAX) if self.class.where(user_id:).count >= MAX
    end
  end
end
