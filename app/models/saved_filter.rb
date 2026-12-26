# A named BookFilter owned by one user. Stores BookFilter#to_params, never raw request params.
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
class SavedFilter < ApplicationRecord
  include LimitedInDemo

  MAX_PARAMS_BYTES = 2048

  belongs_to :user

  normalizes :name, with: ->(name) { name.to_s.strip }
  before_validation { self.params = BookFilter.new(params).to_params }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :user_id, case_sensitive: false }
  validate :params_within_size

  def filter = BookFilter.new(params)

  private
    def params_within_size
      errors.add(:params, :too_long, count: MAX_PARAMS_BYTES) if params.to_json.bytesize > MAX_PARAMS_BYTES
    end
end
