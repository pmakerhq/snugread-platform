# == Schema Information
#
# Table name: users
#
#  id                     :integer          not null, primary key
#  disabled_at            :datetime
#  email_address          :string           not null
#  expires_at             :datetime
#  highlights_returned_on :date
#  locale                 :string
#  magic_link_consumed_at :datetime
#  name                   :string(40)
#  onboarded_at           :datetime
#  password_digest        :string           not null
#  reader_settings        :json             not null
#  role                   :string           default("member"), not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#
# Indexes
#
#  index_users_on_email_address  (email_address) UNIQUE
#
class User < ApplicationRecord
  PASSWORD_MINIMUM_LENGTH = 8
  MAGIC_LINK_EXPIRY = 15.minutes
  READER_FONTS = %w[ publisher serif sans_serif dyslexic ].freeze
  READER_FONT_SIZES = 80..200
  READER_THEMES = %w[ light dark sepia system ].freeze
  READER_MARGINS = %w[ narrow normal wide ].freeze
  READER_DEFAULTS = { "font" => "publisher", "font_size" => 100, "theme" => "system", "margins" => "normal" }.freeze

  class AlreadySetUp < StandardError; end

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :api_tokens, dependent: :destroy
  has_many :collections, dependent: :destroy
  has_many :saved_filters, dependent: :destroy
  has_many :reading_progresses, dependent: :destroy
  has_many :bookmarks, dependent: :destroy
  has_many :reading_lists, dependent: :destroy
  has_many :bulk_operations, dependent: :destroy
  has_many :read_statuses, dependent: :delete_all
  has_many :reading_sessions, dependent: :destroy
  has_many :annotations, dependent: :destroy
  has_many :comic_settings, dependent: :delete_all
  has_many :assistant_requests, dependent: :delete_all
  has_many :recaps, dependent: :delete_all
  has_one :koreader_credential, dependent: :delete
  has_many :koreader_positions, dependent: :delete_all
  has_many :tonight_refusals, dependent: :delete_all
  has_many :shared_goals # deleted by the database

  store_accessor :reader_settings, *READER_DEFAULTS.keys

  enum :role, { admin: "admin", member: "member" }, validate: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  normalizes :name, with: ->(name) { name.gsub(/\p{C}/, "").squish.presence }

  # Single use: the token embeds password_digest, which changes once the invitee picks a password.
  generates_token_for :invitation, expires_in: 7.days do
    password_digest
  end

  # Single use: consuming the link sets magic_link_consumed_at, which invalidates every pending link.
  generates_token_for :magic_link, expires_in: MAGIC_LINK_EXPIRY do
    magic_link_consumed_at
  end

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: PASSWORD_MINIMUM_LENGTH }, allow_nil: true
  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }, allow_nil: true
  # Other readers only see it next to what the user shares with them (ReadingTogether).
  validates :name, length: { maximum: 40 }
  validate :keep_name_in_use, if: -> { name.nil? && name_was }
  validates :font, inclusion: { in: READER_FONTS }
  validates :font_size, numericality: { only_integer: true, in: READER_FONT_SIZES }
  validates :theme, inclusion: { in: READER_THEMES }
  validates :margins, inclusion: { in: READER_MARGINS }
  validate :keep_one_active_admin, on: :update
  before_validation :drop_unknown_reader_settings
  # A visitor of a demo who was made an admin stays.
  before_save { self.expires_at = nil if admin? }

  scope :active, -> { where(disabled_at: nil).and(where(expires_at: nil).or(where(expires_at: Time.current..))) }
  scope :admins, -> { where(role: :admin) }

  # First account of a fresh instance. The transaction re-checks the table so that two
  # simultaneous setups cannot both succeed.
  def self.create_first_admin!(attributes)
    transaction do
      raise AlreadySetUp if exists?
      create!(attributes.merge(role: :admin, onboarded_at: Time.current))
    end
  end

  # Invited users get a random password nobody sees; they choose theirs through the invitation link.
  def self.invite(email_address:, role:)
    create(email_address: email_address, role: role, password: SecureRandom.base58(32))
  end

  def self.find_by_invitation_token(token)
    user = find_by_token_for(:invitation, token)
    user if user&.active?
  end

  # Invited, and never signed in since: such an account holds nothing yet. Tokens are revoked, never deleted.
  def invitation_pending?
    !onboarded? && magic_link_consumed_at.nil? && sessions.none? && api_tokens.none?
  end

  def self.find_by_magic_link_token(token)
    user = find_by_token_for(:magic_link, token)
    user if user&.active?
  end

  # Atomic compare-and-set so two simultaneous clicks cannot both succeed.
  def consume_magic_link
    self.class.where(id: id, magic_link_consumed_at: magic_link_consumed_at).update_all(magic_link_consumed_at: Time.current) == 1
  end

  # Readers see the stored value, else the default; form params arrive as strings.
  READER_DEFAULTS.each do |key, default|
    define_method(key) { super() || default }
  end

  def font_size=(value)
    super(value.to_s.match?(/\A\d+\z/) ? value.to_i : value)
  end

  def reader_settings_with_defaults
    READER_DEFAULTS.keys.index_with { |key| public_send(key) }
  end

  def onboarded?
    onboarded_at.present?
  end

  def active?
    disabled_at.nil? && !expires_at&.past?
  end

  def disabled?
    !active?
  end

  # The visitors of a demo add no file: the others would see it.
  def can_upload? = admin? || !Demo.enabled?

  def disable!
    transaction do
      update!(disabled_at: Time.current)
      sessions.destroy_all
    end
  end

  # What an admin does to an account. False, with the reason in the errors, when it must stay active.
  def disable(by:)
    return disable! if self != by

    errors.add(:base, :own_account)
    false
  rescue ActiveRecord::RecordInvalid
    false
  end

  def enable!
    update!(disabled_at: nil)
  end

  private
    def drop_unknown_reader_settings
      self.reader_settings = reader_settings.slice(*READER_DEFAULTS.keys)
    end

    def keep_name_in_use
      errors.add(:name, :in_use) if annotations.shared.exists? || SharedGoalMember.joined.exists?(user: self)
    end

    def keep_one_active_admin
      return unless was_active_admin? && !(admin? && active?)
      return if User.active.admins.where.not(id: id).exists?

      errors.add(:base, :last_admin)
    end

    def was_active_admin?
      role_was == "admin" && disabled_at_was.nil?
    end
end
