# == Schema Information
#
# Table name: settings
#
#  id                :integer          not null, primary key
#  ai_identification :boolean          default(FALSE), not null
#  write_corrections :boolean          default(TRUE), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#
# Instance-wide switches, one row. AI identification can only be on when a backend is configured
# (ANTHROPIC_API_KEY or OLLAMA_URL); keys are never stored here.
class Setting < ApplicationRecord
  validate :ai_identification_needs_key, if: :ai_identification?
  after_update_commit -> { MetadataWriteBackCatchUpJob.perform_later }, if: -> { saved_change_to_write_corrections?(to: true) }

  def self.instance = first || create!

  def self.ai_identification? = AiIdentification.available? && instance.ai_identification?
  def self.write_corrections? = instance.write_corrections?

  private

  def ai_identification_needs_key
    errors.add(:ai_identification, :no_key) unless AiIdentification.available?
  end
end
