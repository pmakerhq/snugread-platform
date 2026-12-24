module Reader
  # "Search in this book": the field, and the results by chapter that the reader-search controller builds from the
  # two templates. See docs/design-system/components/SearchPanel.md.
  class SearchPanelComponent < ApplicationComponent
    # finished: the whole book has been read, nothing in it is ahead of the reader.
    def initialize(book:, finished:)
      @book = book
      @finished = finished
    end

    private

    # Heads the results found outside the chapters: a cover page, a book without a table of contents.
    def title = @book.title.presence || File.basename(@book.relative_path, ".*")

    def controller_data
      { controller: "dialog reader-search",
        action: "reader:open@window->reader-search#attach reader:relocate@window->reader-search#relocated",
        reader_search_language_value: @book.language, reader_search_progress_value: t("reader.search.searching", percent: "{percent}"),
        reader_search_none_value: t("reader.search.none"), reader_search_none_read_value: t("reader.search.none_read"),
        reader_search_page_value: t("reader.search.page", page: "{page}"), reader_search_matches_value: forms("reader.search.matches"),
        reader_search_more_value: forms("reader.search.more") }
    end

    # Counted in the browser: both plural forms, with a place for the number.
    def forms(key) = { one: t(key, count: 1, number: "{count}"), other: t(key, count: 2, number: "{count}") }.to_json
  end
end
