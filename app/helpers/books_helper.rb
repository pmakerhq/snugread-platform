module BooksHelper
  # Small "from Open Library" caption for a field filled by an enrichment source, or "read from the barcode"
  # for an ISBN identified from the file or its cover.
  def metadata_source_hint(book, field)
    source = book.metadata_sources[field.to_s]
    return unless Book::ENRICHMENT_SOURCES.include?(source) || Book::IDENTIFICATION_SOURCES.include?(source) || source == "ai"

    # i18n-tasks-use t("books.enrichment.source.open_library")
    # i18n-tasks-use t("books.enrichment.source.google_books")
    # i18n-tasks-use t("books.enrichment.source.bnf")
    # i18n-tasks-use t("books.enrichment.source.isbn_text")
    # i18n-tasks-use t("books.enrichment.source.isbn_barcode")
    # i18n-tasks-use t("books.enrichment.source.ocr")
    # i18n-tasks-use t("books.enrichment.source.cover_match")
    # i18n-tasks-use t("books.enrichment.source.ai")
    tag.span(t("books.enrichment.source.#{source}"), class: "block text-sm text-ink-muted")
  end

  # "en" or "en-US" reads as "English" (in the UI locale); an unknown code is shown as stored.
  def language_name(code)
    names = begin
      I18nData.languages(I18n.locale.to_s.upcase)
    rescue I18nData::NoTranslationAvailable
      I18nData.languages("EN")
    end
    names[code.to_s.split(/[-_]/).first.upcase] || code
  end
end
