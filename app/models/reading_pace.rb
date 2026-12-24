# How fast a user reads, measured on their latest sessions: a factor on the average reading time of a book
# (Books::ReadingTime), one for text and one for comics. Until enough was read, the average itself.
class ReadingPace
  SESSIONS = 200
  MEASURED_AFTER = 20.minutes
  # Seconds spent for one second of average reading. Outside, pages were skimmed or the book was left open.
  PLAUSIBLE = (0.2..5.0)

  def initialize(user)
    @user = user
  end

  # Minutes this user needs for a share (0.0-1.0) of the book, rounded up; nil when its length is not known.
  def minutes(book, share = 1)
    (book.estimated_reading_minutes * share * factor(comic: book.comic_like?)).round(3).ceil if book.estimated_reading_minutes.to_i.positive?
  end

  def measured?(book) = factors.key?(book.comic_like?)

  def factor(comic:) = factors.fetch(comic, 1.0)

  private
    # { comic? => factor }, for what was measured.
    def factors
      @factors ||= sessions.group_by(&:first).filter_map { |comic, rows|
        spent = rows.sum { _2 }
        [ comic, spent / rows.sum { _3 } ] if spent >= MEASURED_AFTER
      }.to_h
    end

    # [ comic?, seconds spent, seconds the same share takes on average ]
    def sessions
      rows = @user.reading_sessions.joins(:book).where("reading_sessions.progress_delta > 0 AND books.estimated_reading_minutes > 0")
        .order(started_at: :desc).limit(SESSIONS)
        .pluck("books.format", "books.image_only", :started_at, :ended_at, :progress_delta, "books.estimated_reading_minutes")
      rows.filter_map do |format, image_only, started_at, ended_at, delta, minutes|
        spent = (ended_at - started_at).to_f
        average = (delta * minutes * 60).to_f
        [ Book.new(format:, image_only:).comic_like?, spent, average ] if PLAUSIBLE.cover?(spent / average)
      end
    end
end
