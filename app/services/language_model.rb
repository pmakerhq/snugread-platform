# One question to a language model, one answer as JSON: the transport shared by AiIdentification and
# ReadingAssistant, which decide what is sent and whether the admin allowed it.
#
# Two backends, picked from the environment: Ollama (OLLAMA_URL, runs on your own server, nothing
# leaves it) wins over Anthropic (ANTHROPIC_API_KEY, Claude Haiku). Both get the same Question and
# answer with the same JSON schema.
module LanguageModel
  # Local models on a CPU are slow; a cloud call answers in seconds.
  TIMEOUT = 120

  # images: JPEG bytes. max_tokens: length of the answer, the model's reasoning included.
  # label: starts the log lines, for example "[AiIdentification] book 12".
  Question = Data.define(:label, :system, :text, :images, :schema, :max_tokens) do
    def initialize(label:, system:, text:, schema:, images: [], max_tokens: 2048) = super
  end

  module_function

  def backend
    if ENV["OLLAMA_URL"].present? then Ollama
    elsif ENV["ANTHROPIC_API_KEY"].present? then Claude
    end
  end

  def available? = backend.present?

  # What is asked leaves the server.
  def cloud? = backend == Claude

  # Parsed JSON; nil when no backend is configured, the model refused, answered nothing usable or the request
  # failed for good. Raises Enrichment::RateLimited / TemporaryError so the caller tries again later.
  def ask(...) = backend&.new&.call(Question.new(...))

  # Parses the JSON text a backend returned; nil when it is not JSON.
  def parse(text)
    JSON.parse(text.to_s)
  rescue JSON::ParserError
    nil
  end

  # Token counts only: what was sent and answered is never logged.
  def log(question, source, input_tokens:, output_tokens:, outcome:)
    Rails.logger.info("#{question.label} via #{source}: #{question.images.size} image(s), " \
                      "input_tokens=#{input_tokens} output_tokens=#{output_tokens} #{outcome}")
  end
end
