class SearchResultComponent < ApplicationComponent
  def initialize(book:, snippet: nil, selectable: false)
    @book = book
    @snippet = snippet
    @selectable = selectable
  end

  private
    attr_reader :book

    def title = book.title.presence || File.basename(book.relative_path, ".*")
    def meta = [ book.authors.map(&:name).to_sentence.presence, book.series&.name, book.format.upcase ].compact.join(" · ")

    # Escaped, with <mark> only; blank when the best match was a metadata column already shown above.
    def snippet = BookSearchEntry.highlight(@snippet)
end
