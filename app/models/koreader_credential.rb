# The password KOReader devices sign in with, one per user, never the account password. KOReader sends its
# MD5 with every request, so that MD5 is the secret: only its digest is stored. A fast digest is enough
# because the password is generated (72 random bits), as for ApiToken.
# == Schema Information
#
# Table name: koreader_credentials
#
#  id           :integer          not null, primary key
#  key_digest   :string(64)       not null
#  last_used_at :datetime
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  user_id      :integer          not null
#
# Indexes
#
#  index_koreader_credentials_on_user_id  (user_id) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class KoreaderCredential < ApplicationRecord
  # Lowercase letters only, none that look alike: typed on an e-ink keyboard, without switching layout.
  LETTERS = ([ *"a".."z" ] - %w[ i l o ]).freeze
  LENGTH = 16
  LAST_USED_RESOLUTION = 1.minute
  NO_DIGEST = ApiToken.digest("").freeze

  belongs_to :user

  validates :key_digest, presence: true

  # Returns the new password, shown once. The previous one stops working.
  def self.generate(user)
    password = Array.new(LENGTH) { LETTERS.sample(random: SecureRandom) }.join
    credential = find_or_initialize_by(user:)
    credential.update!(key_digest: digest_of_password(password), last_used_at: nil)
    password
  end

  # The credential behind what a device sends, unless its user is disabled.
  def self.authenticate(username, key)
    credential = joins(:user).merge(User.active).find_by(users: { email_address: User.normalize_value_for(:email_address, username.to_s) })
    matches = ActiveSupport::SecurityUtils.secure_compare(credential&.key_digest || NO_DIGEST, ApiToken.digest(key.to_s))
    credential if matches && credential
  end

  # What KOReader computes before sending: the MD5 of the password, in hexadecimal.
  def self.digest_of_password(password) = ApiToken.digest(OpenSSL::Digest::MD5.hexdigest(password))

  # The device that sent the latest position.
  def last_device = user.koreader_positions.order(:updated_at, :id).last&.device

  # Without changing updated_at, which tells when the password was made. At most one write per minute, however busy the devices are.
  def touch_last_used
    return if last_used_at && last_used_at > LAST_USED_RESOLUTION.ago

    update_column(:last_used_at, Time.current)
  end
end
