# Passwordless sign-in for native clients: the magic link of the web, with a PKCE exchange (RFC 7636, S256) on top.
# Nothing is stored: the emailed link and the code are signed, and both stop working as soon as the user's
# magic_link_consumed_at changes. See docs/decisions/0002-native-sign-in.md for the flow and the threat model.
class NativeSignIn
  CODE_EXPIRY = 2.minutes
  REDIRECT_URI = "snugread://sign-in".freeze
  CHALLENGE_FORMAT = /\A[\w-]{43}\z/
  VERIFIER_FORMAT = /\A[\w.~-]{43,128}\z/

  attr_reader :user, :code_challenge

  class << self
    def find_by_link_token(token) = find_signed(token, :link)
    def find_by_code(code) = find_signed(code, :code)

    def message_verifier
      @message_verifier ||= ActiveSupport::MessageVerifier.new(Rails.application.key_generator.generate_key("native_sign_in"),
        digest: "SHA256", serializer: JSON, url_safe: true)
    end

    private
      def find_signed(message, purpose)
        user_id, consumed_at, code_challenge = message_verifier.verified(message, purpose: purpose)
        user = User.active.find_by(id: user_id) if user_id
        new(user, code_challenge) if user && user.magic_link_consumed_at&.iso8601(6) == consumed_at
      end
  end

  def initialize(user, code_challenge)
    @user = user
    @code_challenge = code_challenge
  end

  def link_token = sign(:link, User::MAGIC_LINK_EXPIRY)

  # The code to hand to the app, or nil when the link was used in the meantime.
  def confirm
    return unless user.consume_magic_link

    user.reload
    sign(:code, CODE_EXPIRY)
  end

  def verified_by?(code_verifier)
    return false unless code_verifier.match?(VERIFIER_FORMAT)

    digest = Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest(code_verifier), padding: false)
    ActiveSupport::SecurityUtils.secure_compare(digest, code_challenge)
  end

  private
    def sign(purpose, expires_in)
      self.class.message_verifier.generate([ user.id, user.magic_link_consumed_at&.iso8601(6), code_challenge ], purpose: purpose, expires_in: expires_in)
    end
end
