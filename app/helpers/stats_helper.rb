module StatsHelper
  # "45 min", "2 h 05 min"
  def stats_duration(seconds)
    minutes = (seconds / 60.0).round
    return t("stats.duration.minutes", count: minutes) if minutes < 60

    t("stats.duration.hours_minutes", hours: number_with_delimiter(minutes / 60), minutes: format("%02d", minutes % 60))
  end

  # "41 h 20 min with 17 books, 14 finished". Never says that nothing was finished.
  def year_summary(year)
    return t("stats.years.summary.marked", count: year.marked_count) if year.books_count.zero?

    read = t("stats.years.summary.read", time: stats_duration(year.seconds), count: year.books_count)
    return read if year.books_finished.zero?
    return "#{read}, #{t("stats.years.summary.only_one_finished")}" if year.books_count == 1

    "#{read}, #{t("stats.years.summary.finished", count: year.books_finished)}"
  end

  # "3 h 10 min on November 12, with Emma": the book with the most time when there were several.
  def year_evening(evening)
    words = { time: stats_duration(evening.seconds), date: year_date(evening.date), title: stats_book_title(evening.books.first) }
    evening.books.one? ? t("stats.years.evening.one_book", **words) : t("stats.years.evening.several_books", **words)
  end

  # French writes "1er janvier", then "2 janvier".
  def year_date(date) = l(date, format: date.day == 1 ? t("stats.years.evening.first_format") : t("stats.years.evening.date_format"))

  def stats_book_title(book) = book.title.presence || File.basename(book.relative_path, ".*")
end
