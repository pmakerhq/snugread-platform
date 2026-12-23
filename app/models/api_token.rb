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
class ApiToken < ApplicationRecord
  PREFIX = "snugread_".freeze
  LAST_USED_RESOLUTION = 1.minute

  belongs_to :user

  validates :name, presence: true
  validates :name, length: { maximum: 100 }, on: :create

  scope :active, -> { where(revoked_at: nil) }

  # Returns [record, plaintext]. The plaintext is never stored: only its SHA-256 digest.
  def self.generate(user:, name:)
    plaintext = PREFIX + SecureRandom.base58(32)
    [ create(user: user, name: name, token_digest: digest(plaintext)), plaintext ]
  end

  # The token behind a plaintext, unless revoked or its user is disabled. The unique digest index does the lookup.
  def self.authenticate(plaintext)
    return if plaintext.blank?

    active.joins(:user).merge(User.active).find_by(token_digest: digest(plaintext))
  end

  def self.digest(plaintext)
    OpenSSL::Digest::SHA256.hexdigest(plaintext)
  end

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end

  def revoked?
    revoked_at.present?
  end

  # At most one write per minute, however busy the client is.
  def touch_last_used
    return if last_used_at && last_used_at > LAST_USED_RESOLUTION.ago

    update_column(:last_used_at, Time.current)
  end
end
