module BooksHelper
  # Small "from Open Library" caption for a field filled by an enrichment source.
  def metadata_source_hint(book, field)
    source = book.metadata_sources[field.to_s]
    return unless Book::ENRICHMENT_SOURCES.include?(source)

    # i18n-tasks-use t("books.enrichment.source.open_library")
    # i18n-tasks-use t("books.enrichment.source.google_books")
    tag.span(t("books.enrichment.source.#{source}"), class: "block text-sm text-ink-muted")
  end
end
