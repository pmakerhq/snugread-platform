require "rails_helper"

# == Schema Information
#
# Table name: bulk_operations
#
#  id              :integer          not null, primary key
#  action          :string           not null
#  book_ids        :json             not null
#  failed_count    :integer          default(0), not null
#  failures        :json             not null
#  finished_at     :datetime
#  params          :json             not null
#  status          :string           default("pending"), not null
#  succeeded_count :integer          default(0), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  user_id         :integer          not null
#
# Indexes
#
#  index_bulk_operations_on_created_at              (created_at)
#  index_bulk_operations_on_user_id_and_created_at  (user_id,created_at)
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe BulkOperation do
  let(:admin) { create(:user, :admin) }
  let(:member) { create(:user) }

  def build_operation(user, action, ids: [ 1 ])
    described_class.new(user: user, action: action, book_ids: ids)
  end

  it "accepts every action from an admin" do
    expect(described_class::ACTIONS).to all(satisfy { |action| build_operation(admin, action).valid? })
  end

  it "reserves library changes to admins" do
    operation = build_operation(member, "set_language")

    expect(operation).not_to be_valid
    expect(operation.errors[:action]).to include("is reserved for administrators")
  end

  it "lets members add books to a collection" do
    expect(build_operation(member, "add_to_collection")).to be_valid
  end

  it "rejects unknown actions" do
    expect(build_operation(admin, "explode")).not_to be_valid
  end

  it "needs between 1 and 100 books" do
    expect(build_operation(admin, "set_language", ids: [])).not_to be_valid
    expect(build_operation(admin, "set_language", ids: (1..100).to_a)).to be_valid
    expect(build_operation(admin, "set_language", ids: (1..101).to_a)).not_to be_valid
  end

  it "starts pending and keeps books in the selected order" do
    first = create(:book)
    second = create(:book)
    operation = build_operation(admin, "set_language", ids: [ second.id, first.id ])

    expect(operation).to be_pending
    expect(operation.books).to eq([ second, first ])
  end

  it "expires after 30 days" do
    old = described_class.create!(user: admin, action: "set_language", book_ids: [ 1 ], created_at: 31.days.ago)
    recent = described_class.create!(user: admin, action: "set_language", book_ids: [ 1 ])

    expect(described_class.expired).to contain_exactly(old)
    expect(described_class.expired).not_to include(recent)
  end
end
