# One book for tonight, with the reason, and what fits the time the user has (docs/v2.md, section 9).
# Every reason is a fact read from the user's own data. Books refused today, books that cannot be opened and
# other users' reading never come in.
class Tonight
  # What was read or finished within this time comes first; older reading comes after what the user planned.
  RECENT = 60.days
  READING = 10
  FINISHED = 10
  LISTS = 5
  # A book this close to its end is suggested for what is left of it.
  LAST_STRETCH = 60

  Reason = Data.define(:code, :values) do
    def to_s = I18n.t("tonight.reasons.#{code}", **values)
  end
  # time: when the user last read it, or finished the volume before it; nil for the other reasons.
  Candidate = Data.define(:book, :reason, :time)

  attr_reader :user

  def initialize(user)
    @user = user
  end

  # Nil when nothing is left to suggest today, or when there is no book at all.
  def suggestion
    return @suggestion if defined?(@suggestion)

    @suggestion = recent.first || from_lists || to_read || older.first || newest || read_again
  end

  # Current books and the next volumes of finished ones, latest first.
  def recent = activity.first

  # Books that fit in this many minutes.
  def fits(minutes) = Fits.new(self, minutes).to_a

  # Something was refused today, so an empty suggestion can be undone.
  def refused? = refused_ids.any?

  # Books that open in the reader and were not refused today.
  def books = Book.browsable.ready.where.not(id: refused_ids)

  # Books the user has neither opened nor given a status.
  def untouched
    books.where("NOT EXISTS (SELECT 1 FROM read_statuses WHERE book_id = books.id AND user_id = :id) AND " \
                "NOT EXISTS (SELECT 1 FROM reading_progresses WHERE book_id = books.id AND user_id = :id)", id: user.id)
  end

  # Nobody starts a series at its seventh volume.
  def self.series_starts(books) = books.where("books.series_id IS NULL OR books.series_position IS NULL OR books.series_position <= 1")

  def pace = @pace ||= ReadingPace.new(user)
  def progresses_of(ids) = user.reading_progresses.where(book_id: ids).index_by(&:book_id)

  private
    def refused_ids = @refused_ids ||= user.tonight_refusals.active.pluck(:book_id)

    def older = activity.last

    # [ within RECENT, before ]
    def activity
      @activity ||= (current + next_volumes).sort_by.with_index { |candidate, index| [ -candidate.time.to_f, index ] }
        .uniq { _1.book.id }.partition { _1.time > RECENT.ago }
    end

    def current
      last_read = "COALESCE(reading_progresses.updated_at, read_statuses.updated_at)"
      statuses = user.read_statuses.reading.joins(:book).merge(books)
        .joins("LEFT JOIN reading_progresses ON reading_progresses.book_id = books.id AND reading_progresses.user_id = read_statuses.user_id")
        .order(Arel.sql("#{last_read} DESC, books.id DESC")).limit(READING).preload(:book).to_a
      progresses = progresses_of(statuses.map(&:book_id))
      statuses.map do |status|
        progress = progresses[status.book_id]
        Candidate.new(status.book, current_reason(status.book, progress), progress&.updated_at || status.updated_at)
      end
    end

    def current_reason(book, progress)
      # At the end already: opened again, or marked by hand.
      return reason(:marked_reading) if progress.nil? || progress.percentage >= ReadStatus::FINISHED_AT

      left = pace.minutes(book, 1 - progress.percentage)
      percent = (progress.percentage * 100).floor
      recent = progress.updated_at > RECENT.ago
      if left && left <= LAST_STRETCH
        reason(pace.measured?(book) ? :last_stretch : :last_stretch_estimated, count: left)
      elsif percent.positive?
        # How long ago a book was dropped is nobody's business: no guilt.
        recent ? reason(:reading, percent:, ago: ago(progress.updated_at)) : reason(:started, percent:)
      else
        recent ? reason(:opened, ago: ago(progress.updated_at)) : reason(:marked_reading)
      end
    end

    # The volume after each of the latest finished ones, unless it is missing here, read, being read or refused.
    def next_volumes
      finished = user.read_statuses.read.joins(:book).where.not(books: { series_id: nil }).where.not(books: { series_position: nil })
        .order("read_statuses.finished_at DESC, books.series_position DESC").limit(FINISHED).preload(book: :series).to_a
      return [] if finished.empty?

      followers = finished.map { following(_1.book) }.reduce(:or).order(:series_position, :id).group_by(&:series_id)
      taken = refused_ids | user.read_statuses.where(book: followers.values.flatten, status: %i[ reading read ]).pluck(:book_id)
      finished.filter_map do |status|
        volumes = followers.fetch(status.book.series_id, []).select { _1.series_position > status.book.series_position }
        # Two files of the same volume are one book to the reader.
        copies = volumes.take_while { _1.series_position == volumes.first.series_position }
        next if copies.empty? || copies.any? { taken.include?(_1.id) }

        Candidate.new(copies.first, next_reason(status), status.finished_at)
      end
    end

    # Volume 3 is not next after volume 1 when volume 2 is not in the library.
    def following(book)
      Book.browsable.ready.where(series_id: book.series_id)
        .where("books.series_position > ? AND books.series_position <= ?", book.series_position, book.series_position.floor + 1)
    end

    def next_reason(status)
      values = { series: status.book.series.name, title: status.book.title.presence || File.basename(status.book.relative_path, ".*") }
      status.automatic? ? reason(:next_in_series, **values, ago: ago(status.finished_at)) : reason(:next_in_series_marked, **values)
    end

    # The first unfinished book of a list. When it is refused, the list has nothing else to say today.
    def from_lists
      user.reading_lists.order(updated_at: :desc, id: :desc).limit(LISTS).each do |list|
        book = Book.browsable.ready.joins(:reading_list_items).where(reading_list_items: { reading_list_id: list.id })
          .where.not(id: user.read_statuses.read.select(:book_id)).order("reading_list_items.position").first
        return Candidate.new(book, reason(:reading_list, list: list.name), nil) if book && refused_ids.exclude?(book.id)
      end
      nil
    end

    def to_read
      book = books.with_read_status(user, :to_read).order("read_statuses.updated_at DESC, books.id DESC").first
      Candidate.new(book, reason(:to_read), nil) if book
    end

    def newest
      unread = untouched.order(created_at: :desc, id: :desc)
      book = self.class.series_starts(unread).first || unread.first
      Candidate.new(book, reason(:newest, ago: ago(book.created_at)), nil) if book
    end

    # Every book here is read: the one finished the longest ago.
    def read_again
      status = user.read_statuses.read.joins(:book).merge(books).order(:finished_at, :id).includes(:book).first or return
      why = status.automatic? ? reason(:read_again, ago: ago(status.finished_at)) : reason(:read_again_marked)
      Candidate.new(status.book, why, nil)
    end

    def reason(code, **values) = Reason.new(code, values)
    def ago(time) = ApplicationController.helpers.time_ago_in_words(time)
end
