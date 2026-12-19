require "rails_helper"

# == Schema Information
#
# Table name: saved_filters
#
#  id         :integer          not null, primary key
#  name       :string(100)      not null
#  params     :json             not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_saved_filters_on_user_id           (user_id)
#  index_saved_filters_on_user_id_and_name  (user_id,name) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe SavedFilter do
  subject(:saved_filter) { build(:saved_filter, name: "French comics") }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_most(100) }

  it "validates names case-insensitively per user" do # rubocop:disable RSpec/MultipleExpectations
    saved_filter.save!
    expect(build(:saved_filter, user: saved_filter.user, name: "french COMICS")).not_to be_valid
    expect(build(:saved_filter, name: "French comics")).to be_valid
  end

  it "stores sanitized BookFilter params only" do
    saved_filter.params = { "language" => "fr", "sort" => "drop_table", "evil" => "1" }
    saved_filter.save!
    expect(saved_filter.reload.params).to eq("language" => "fr")
  end

  it "caps the size of params" do
    saved_filter.params = { "library_ids" => (1..1000).to_a }
    expect(saved_filter).not_to be_valid
  end

  it "is deleted with its user" do
    saved_filter.save!
    expect { saved_filter.user.destroy }.to change(described_class, :count).by(-1)
  end
end
