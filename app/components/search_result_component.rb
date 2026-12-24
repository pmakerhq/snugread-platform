class SearchResultComponent < ApplicationComponent
  # match: a Search::Closest::Match, whose snippet then says where it comes from.
  def initialize(book:, snippet: nil, selectable: false, match: nil)
    @book = book
    @snippet = snippet
    @selectable = selectable
    @match = match
  end

  private
    attr_reader :book

    def title = book.title.presence || File.basename(book.relative_path, ".*")
    def meta = [ book.authors.map(&:name).to_sentence.presence, book.series&.name, book.format.upcase ].compact.join(" · ")

    # Nil for words: they are marked in the snippet.
    def reason
      case @match&.kind
      when "about" then @snippet.present? ? t("search_result_component.reasons.about") : t("search_result_component.reasons.metadata")
      when "opening" then t("search_result_component.reasons.opening")
      when "passage" then @match.section.present? ? t("search_result_component.reasons.passage_in", section: @match.section.truncate(60)) : t("search_result_component.reasons.passage")
      end
    end

    # Escaped, with <mark> only; blank when the best match was a metadata column already shown above.
    def snippet = BookSearchEntry.highlight(@snippet)
end
