module Stats
  # The poster of a year: a canvas the browser draws from the words and covers of the page (year_poster_controller.js),
  # and the button that saves it. Hidden without JavaScript. See docs/design-system/components/YearPoster.md.
  class YearPosterComponent < ApplicationComponent
    COVERS_LIMIT = 48
    WIDTH = 1200
    HEIGHT = 1800

    # books: the covers, in order; lines: the sentences of the page, the first one larger.
    def initialize(year:, books:, lines:)
      @year = year
      @books = books
      @lines = lines
    end

    def title = @year.current? ? t("stats.poster.title_so_far") : t("stats.poster.title")

    def more = (t("stats.years.more", count: @books.size - COVERS_LIMIT) if @books.size > COVERS_LIMIT)

    # One book is drawn at 540px, forty-eight at about 100: the smallest variant that stays sharp.
    def covers
      shown = @books.first(COVERS_LIMIT)
      variant = { 1..3 => :large, 4..12 => :medium }.find { |range, _| range.cover?(shown.size) }&.last || :thumb
      shown.map do |book|
        { src: (helpers.url_for(book.cover.variant(variant)) if book.cover.attached?), title: helpers.stats_book_title(book), color: book.id % 6 + 1 }
      end
    end

    def controller_data
      { controller: "year-poster", year_poster_year_value: @year.year, year_poster_title_value: title, year_poster_lines_value: @lines.to_json,
        year_poster_more_value: more.to_s, year_poster_covers_value: covers.to_json, year_poster_filename_value: "snugread-#{@year.year}.png" }
    end
  end
end
