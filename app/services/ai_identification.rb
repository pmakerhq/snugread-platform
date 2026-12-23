# Optional AI identification (off by default, see Setting): when analysis, path parsing and the
# online providers leave a book without a trustworthy author, title or series, a vision model looks
# at its first pages and says which book it is. Enrichment::Run then asks the providers to confirm
# the answer before anything is applied. Pure: returns an Answer (or nil), never touches the database.
#
# The backend, Ollama or Anthropic, is the one of LanguageModel; it gets a Request and answers with SCHEMA.
module AiIdentification
  CONFIDENCES = %w[ high medium low ].freeze
  FIELDS = %w[ title authors series series_position language isbn publisher ].freeze

  NULLABLE_STRING = { anyOf: [ { type: "string" }, { type: "null" } ] }.freeze
  SCHEMA = {
    type: "object",
    additionalProperties: false,
    required: FIELDS + %w[ confidence read_on_pages ],
    properties: {
      title: { type: "string", description: "Title of this volume as printed, without the series name when it is printed apart." },
      authors: { type: "array", items: { type: "string" }, description: "Writers and artists as \"First Last\", in credit order." },
      series: NULLABLE_STRING,
      series_position: { anyOf: [ { type: "number" }, { type: "null" } ] },
      language: { **NULLABLE_STRING, description: "ISO 639-1 code of the book's text." },
      isbn: NULLABLE_STRING,
      publisher: NULLABLE_STRING,
      confidence: { type: "string", enum: CONFIDENCES,
                    description: "high only when the title and authors are printed on the pages and agree with each other." },
      read_on_pages: { type: "array", items: { type: "string", enum: FIELDS },
                       description: "Fields read on the page images; the others were inferred." }
    }
  }.freeze

  PROMPT = <<~TEXT.freeze
    You identify books in a personal e-book library from their first pages.
    The page images (cover, title page, copyright page) are the primary evidence: read what is printed on them,
    such as the title, series name and volume number, authors and artists, publisher, ISBN and year.
    The file path and the embedded metadata are hints only and are often wrong: they may name the conversion
    tool, the scanner or the uploader instead of the author. Never copy a value from them unless the pages agree.
    List in read_on_pages only the fields you read on the page images. Use null for anything
    you cannot tell, and set confidence to low when you are guessing which book this is.
  TEXT

  # authors: [String]; read: the fields the model read on the pages (it inferred the rest).
  Answer = Data.define(:title, :authors, :series, :series_position, :language, :isbn, :publisher, :confidence, :read) do
    def high? = confidence == "high"

    # The answer as metadata, for Book#assign_metadata.
    def to_result(only: FIELDS)
      values = { title:, series:, series_position:, language:, isbn:, publisher:,
                 authors: authors.map { { name: SortName.display_person(_1), sort_name: SortName.person(_1), role: "author" } } }
      Extractors::Result.new(**values.slice(*only.map(&:to_sym)))
    end
  end

  module_function

  # A backend is configured; the admin still has to turn the feature on (Setting.ai_identification?).
  def available? = LanguageModel.available?

  # Answer, or nil when the model refused, answered nothing usable or the request failed for good.
  # Raises Enrichment::RateLimited / TemporaryError so the caller cools the backend down.
  def call(book)
    return unless available?

    request = Request.new(book)
    answer(LanguageModel.ask(label: "[AiIdentification] book #{book.id}", system: PROMPT, text: request.text, images: request.images, schema: SCHEMA))
  end

  # Model JSON to an Answer; nil for anything that does not fit the schema.
  def answer(data)
    return unless data.is_a?(Hash)

    title = Extractors.clean(data["title"])
    confidence = data["confidence"].to_s
    return unless title && CONFIDENCES.include?(confidence)

    position = BigDecimal(data["series_position"].to_s, exception: false) unless data["series_position"].nil?
    Answer.new(
      title:,
      authors: Array(data["authors"]).filter_map { Extractors.clean(_1) }.uniq,
      series: Extractors.clean(data["series"]),
      series_position: (position if position && !position.negative?),
      language: Extractors.language(data["language"]),
      isbn: Extractors::Isbn.normalize(data["isbn"].to_s),
      publisher: Extractors.clean(data["publisher"]),
      confidence:,
      read: Array(data["read_on_pages"]).map(&:to_s) & FIELDS
    )
  end
end
