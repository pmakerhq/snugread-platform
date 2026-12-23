# == Schema Information
#
# Table name: settings
#
#  id                :integer          not null, primary key
#  ai_identification :boolean          default(FALSE), not null
#  write_corrections :boolean          default(TRUE), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  server_identifier :string(36)       not null
#
# Instance-wide switches, one row. AI identification can only be on when a backend is configured
# (ANTHROPIC_API_KEY or OLLAMA_URL); keys are never stored here.
# The row also holds the public identifier of the server, which must never change: see GET /api/v1/server.
class Setting < ApplicationRecord
  attribute :server_identifier, default: -> { SecureRandom.uuid }

  validate :ai_identification_needs_key, if: :ai_identification?
  after_update_commit -> { MetadataWriteBackCatchUpJob.perform_later }, if: -> { saved_change_to_write_corrections?(to: true) }

  # The transaction takes the write lock of SQLite, so two processes never create two rows. "lock" skips the query cache,
  # which still holds the empty answer of the first query.
  def self.instance = first || transaction { lock.first || create! }

  def self.ai_identification? = AiIdentification.available? && instance.ai_identification?
  def self.write_corrections? = instance.write_corrections?

  private

  def ai_identification_needs_key
    errors.add(:ai_identification, :no_key) unless AiIdentification.available?
  end
end
