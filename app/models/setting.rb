# == Schema Information
#
# Table name: settings
#
#  id                      :integer          not null, primary key
#  ai_identification       :boolean          default(FALSE), not null
#  reading_assistant       :boolean          default(FALSE), not null
#  reading_assistant_cloud :boolean          default(FALSE), not null
#  server_identifier       :string(36)       not null
#  transcription_host      :string
#  wiktionary_lookup       :boolean          default(FALSE), not null
#  write_corrections       :boolean          default(TRUE), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#
# Instance-wide switches, one row. AI identification can only be on when a backend is configured
# (ANTHROPIC_API_KEY or OLLAMA_URL); keys are never stored here.
# The reading assistant sends book text to the same backend. When that is Anthropic the text leaves the server, which
# takes a second confirmation of its own, reading_assistant_cloud. It is asked again after the assistant was turned
# off, or once books went to a local model: a key added later never makes text leave without a yes.
# The row also holds the public identifier of the server, which must never change: see GET /api/v1/server.
class Setting < ApplicationRecord
  attribute :server_identifier, default: -> { SecureRandom.uuid }

  before_validation :forget_cloud_confirmation
  validate :ai_identification_needs_key, if: :ai_identification?
  validate :reading_assistant_needs_backend, if: -> { reading_assistant? && reading_assistant_changed? }
  validate -> { errors.add(:transcription, :no_server) if @transcription_without_server }
  validate :cloud_needs_confirmation, if: -> { reading_assistant? && (reading_assistant_changed? || reading_assistant_cloud_changed?) }
  after_update_commit -> { MetadataWriteBackCatchUpJob.perform_later }, if: -> { saved_change_to_write_corrections?(to: true) }
  after_update_commit -> { MeaningIndexJob.wake }, if: -> { saved_change_to_reading_assistant?(to: true) }

  # The transaction takes the write lock of SQLite, so two processes never create two rows. "lock" skips the query cache,
  # which still holds the empty answer of the first query.
  def self.instance = first || transaction { lock.first || create! }

  def self.ai_identification? = AiIdentification.available? && instance.ai_identification?
  def self.reading_assistant? = ReadingAssistant.available? && instance.reading_assistant_allowed?
  # Turned on with the assistant, once an embedding model is configured too. Always computed on the admin's own Ollama.
  def self.search_by_meaning? = Embeddings.available? && instance.reading_assistant?
  def self.write_corrections? = instance.write_corrections?
  # Whether words that no dictionary of the server knows are looked up on Wiktionary.
  def self.wiktionary_lookup? = instance.wiktionary_lookup?
  def self.transcription? = instance.transcription

  # Turned on, and confirmed when the text leaves the server. False after a switch from Ollama to Anthropic.
  def reading_assistant_allowed? = reading_assistant? && (!LanguageModel.cloud? || reading_assistant_cloud?)

  # Whether the audio of audiobooks may go to the transcription server. The yes is for one server, by name: another
  # address in SNUGREAD_TRANSCRIBE_URL asks again.
  def transcription = transcription_host.present? && transcription_host == Audiobooks::Transcriber.host

  def transcription=(value)
    wanted = ActiveModel::Type::Boolean.new.cast(value)
    self.transcription_host = (Audiobooks::Transcriber.host if wanted)
    @transcription_without_server = wanted && transcription_host.nil?
  end

  private

  def forget_cloud_confirmation
    self.reading_assistant_cloud = false unless reading_assistant? && LanguageModel.cloud?
  end

  def reading_assistant_needs_backend
    if ReadingAssistant::USES.empty? then errors.add(:reading_assistant, :unused)
    elsif !ReadingAssistant.available? then errors.add(:reading_assistant, :no_key)
    end
  end

  def cloud_needs_confirmation
    errors.add(:reading_assistant_cloud, :unconfirmed) if ReadingAssistant.available? && LanguageModel.cloud? && !reading_assistant_cloud?
  end

  def ai_identification_needs_key
    errors.add(:ai_identification, :no_key) unless AiIdentification.available?
  end
end
