module Reader
  # The selected passage as an image in the colors of the page, or as text. Drawn by the browser (reader-quote controller) and
  # never sent to the server. See docs/design-system/components/QuoteSheet.md.
  class QuoteSheetComponent < ApplicationComponent
    def initialize(book:)
      @book = book
    end

    private

    def controller_data
      { controller: "dialog reader-quote", action: "reader:selection@window->reader-quote#select",
        reader_quote_title_value: title, reader_quote_author_value: @book.authors.map(&:name).to_sentence,
        reader_quote_cover_value: (url_for(@book.cover.variant(:medium)) if @book.cover.attached?),
        reader_quote_filename_value: "#{[ t("reader.quote.filename"), title.parameterize.presence ].compact.join("-").first(80)}.png",
        reader_quote_copied_value: t("reader.quote.copied"), reader_quote_failed_value: t("reader.quote.share_failed") }
    end

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")
  end
end
