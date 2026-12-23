require "rails_helper"

# == Schema Information
#
# Table name: koreader_positions
#
#  id         :integer          not null, primary key
#  device     :string           not null
#  document   :string(64)       not null
#  percentage :float            not null
#  progress   :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  device_id  :string
#  user_id    :integer          not null
#
# Indexes
#
#  index_koreader_positions_on_user_id_and_document    (user_id,document) UNIQUE
#  index_koreader_positions_on_user_id_and_updated_at  (user_id,updated_at)
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe KoreaderPosition do
  let(:user) { create(:user) }

  def push(document, **attributes)
    described_class.push!(user:, document:, progress: "1", percentage: 0.1, device: "Kitchen", device_id: "A", **attributes)
  end

  it "keeps the most recent documents of a user" do
    stub_const("KoreaderPosition::MAX_PER_USER", 2)
    other = create(:koreader_position)
    %w[ a b ].each_with_index { |document, index| travel_to(index.minutes.from_now) { push(document) } }
    travel_to(1.hour.from_now) { push("a") }
    travel_to(2.hours.from_now) { push("c") }
    expect(user.koreader_positions.pluck(:document)).to match_array(%w[ a c ])
    expect(described_class.exists?(other.id)).to be(true)
  end
end
