module BooksHelper
  # Small "from Open Library" caption for a field filled by an enrichment source.
  def metadata_source_hint(book, field)
    source = book.metadata_sources[field.to_s]
    return unless Book::ENRICHMENT_SOURCES.include?(source)

    # i18n-tasks-use t("books.enrichment.source.open_library")
    # i18n-tasks-use t("books.enrichment.source.google_books")
    # i18n-tasks-use t("books.enrichment.source.bnf")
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
