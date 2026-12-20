# Page count ("about 320 pages" for reflowable formats) and estimated reading time of a book.
# Renders nothing when neither is known.
class BookLengthComponent < ApplicationComponent
  # small: the card size (body-sm); otherwise the text inherits the size around it (the book page's metadata list).
  def initialize(book:, small: true)
    @book = book
    @small = small
  end

  def render?
    pages.present? || minutes.present?
  end

  def call
    parts = [ pages_text, minutes_tag ].compact
    tag.span(safe_join(parts, " · "), class: class_names("text-ink-muted", "text-body-sm": @small))
  end

  private
    def pages = @pages ||= Books::ReadingTime.pages_for(@book)
    def minutes = @book.estimated_reading_minutes

    def pages_text
      return unless pages

      count, estimated = pages
      estimated ? t("book_length.pages_estimated", count: count) : t("book_length.pages", count: count)
    end

    def minutes_tag
      return unless minutes

      hours, rest = minutes.divmod(60)
      short = hours.zero? ? t("book_length.minutes", count: rest) : (rest.zero? ? t("book_length.hours", count: hours) : t("book_length.hours_minutes", hours: hours, minutes: rest))
      spoken = hours.zero? ? t("book_length.spoken_minutes", count: rest) : (rest.zero? ? t("book_length.spoken_hours", count: hours) : t("book_length.spoken_hours_minutes", hours: t("book_length.spoken_hours", count: hours), minutes: t("book_length.spoken_minutes", count: rest)))
      tag.span(short, aria: { label: t("book_length.reading_time_label", duration: spoken) })
    end
end
