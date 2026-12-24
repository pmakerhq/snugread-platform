module ReadingTogetherHelper
  # "Chapter 12 · 42%", after "Read up to the end of" when chapters are listed, else after "Read up to".
  def stop_option(stop, chapters:)
    return chapters ? t("reading_together.new.the_book") : t("reading_together.new.end_of_book") if stop.percentage >= 1

    [ stop.title&.squish&.truncate(80), t("reading_together.new.at", percent: (stop.percentage * 100).round) ].compact.join(" · ")
  end
end
