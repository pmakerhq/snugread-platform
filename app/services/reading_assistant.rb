# Optional help with the text of a book (off by default, see Setting.reading_assistant?): a feature gives
# instructions, text and a JSON schema, and gets the answer as parsed JSON. Only a client: it never picks the
# text. Features take it from Books::ReadText, which stops at the reader's position.
module ReadingAssistant
  # Features that use it, named under admin.settings.show.assistant.uses in the locale files. While there is
  # none, the setting stays out of the settings page and cannot be turned on.
  USES = %i[ recap characters ].freeze

  # Room for a chapter summary and the model's own reasoning.
  MAX_TOKENS = 8000

  # The model refused or answered nothing usable.
  class NoAnswer < StandardError; end

  module_function

  # A feature needs it and a backend is configured; the admin still has to turn it on.
  def available? = USES.any? && LanguageModel.available?

  # Parsed JSON, or nil when it is off or the model gave nothing usable: features then do without.
  # Raises Enrichment::RateLimited / TemporaryError like AiIdentification.call.
  def call(book:, system:, text:, schema:, max_tokens: MAX_TOKENS)
    return unless Setting.reading_assistant?

    LanguageModel.ask(label: "[ReadingAssistant] book #{book.id}", system:, text:, schema:, max_tokens:)
  end
end
