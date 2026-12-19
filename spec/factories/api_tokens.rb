# == Schema Information
#
# Table name: api_tokens
#
#  id           :integer          not null, primary key
#  last_used_at :datetime
#  name         :string           not null
#  revoked_at   :datetime
#  token_digest :string           not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  user_id      :integer          not null
#
# Indexes
#
#  index_api_tokens_on_token_digest  (token_digest) UNIQUE
#  index_api_tokens_on_user_id       (user_id)
#
# Foreign Keys
#
#  user_id  (user_id => users.id)
#
FactoryBot.define do
  factory :api_token do
    user
    sequence(:name) { |n| "Token #{n}" }
    token_digest { ApiToken.digest(SecureRandom.hex(16)) }
  end
end
