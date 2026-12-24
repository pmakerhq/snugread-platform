# One calendar year of a user's reading, with the definitions of ReadingStats: the figures of the year page
# are the ones the statistics page would give for the same days.
class YearInReading < ReadingStats
  EVENING_STARTS = 18
  EVENING_ENDS = 5 # the next morning: reading past midnight belongs to the evening it started
  SHORTEST_EVENING = 15.minutes # less is not worth telling
  TOP_AUTHORS = 5
  LIST_LIMIT = 12 # of the books not finished here; their count is given

  Evening = Data.define(:date, :seconds, :books)
  Finish = Data.define(:book, :date)

  attr_reader :year

  # Years with something to show, latest first.
  def self.years(user:, zone: Time.zone)
    times = [ user.reading_sessions, marks(user) ].zip(%i[ started_at finished_at ]).flat_map { |rows, column| rows.pluck(column) }
    times.map { |time| time.in_time_zone(zone).year }.uniq.sort.reverse
  end

  # Books read according to their status alone: marked by hand, or finished before sessions were recorded.
  def self.marks(user)
    user.read_statuses.read.where.not(finished_at: nil).where.not(book_id: user.reading_sessions.where(finished: true).select(:book_id))
  end

  # The year asked for: the current one, or a past one with something to show.
  def self.find(user:, year:)
    year = year.to_i
    raise ActiveRecord::RecordNotFound unless year == Time.zone.today.year || years(user:).include?(year)

    new(user:, year:)
  end

  def initialize(user:, year:, zone: Time.zone)
    super(user:, period: "year", zone:)
    @year = year
  end

  def since = @zone.local(year, 1, 1)
  def before = @zone.local(year + 1, 1, 1)
  def current? = year == @today.year
  def empty? = books_count.zero? && marked_count.zero?

  # Finishes of the year in reading order.
  def finished
    @finished ||= begin
      books = with_cards(Book.where(id: finishes.keys)).index_by(&:id)
      finishes.sort_by { |id, time| [ time, id ] }.map { |id, time| Finish.new(books.fetch(id), time.in_time_zone(@zone).to_date) }
    end
  end

  # Books with reading time this year, neither finished in it nor marked as read, most time first.
  def also_read = @also_read ||= with_cards(others.limit(LIST_LIMIT)).to_a
  def also_read_count = others.except(:select, :order, :group).distinct.count(:id)

  # Kept apart from the finished books, as on the statistics page: nothing was measured, and the date is the day of the click.
  def marked_count = marks.count

  # The latest ones: a whole library can be marked as read in one go.
  def marked
    @marked ||= with_cards(Book.joins(:read_statuses).merge(marks).reorder("read_statuses.finished_at DESC", "books.id DESC").limit(LIST_LIMIT)).to_a
  end

  # The evening with the most reading, or nil. Only the part of a session between 18:00 and 05:00 counts.
  def longest_evening
    return @longest_evening if defined?(@longest_evening)

    evenings = Hash.new { |hash, date| hash[date] = Hash.new(0) }
    scope.order(:started_at, :id).pluck(:started_at, :ended_at, :book_id).each do |started_at, ended_at, book_id|
      local = started_at.in_time_zone(@zone)
      date = local.hour < EVENING_ENDS ? local.to_date - 1 : local.to_date
      seconds = [ ended_at, at(date + 1, EVENING_ENDS) ].min - [ started_at, at(date, EVENING_STARTS) ].max
      # Reading after midnight on January 1 is part of last year's evening, and of neither year's record.
      evenings[date][book_id] += seconds.to_i if seconds.positive? && date.year == year
    end
    date, by_book = evenings.max_by { |_, seconds| seconds.values.sum }
    @longest_evening = evening(date, by_book) if by_book && by_book.values.sum >= SHORTEST_EVENING
  end

  # Most time first, with it in `seconds`. A book with two authors counts for both.
  def authors
    @authors ||= Author.joins(book_authors: { book: :reading_sessions }).merge(scope).where(book_authors: { role: "author" })
      .group("authors.id").select("authors.*, SUM(strftime('%s', reading_sessions.ended_at) - strftime('%s', reading_sessions.started_at)) AS seconds")
      .order("seconds DESC", "authors.id").limit(TOP_AUTHORS).to_a
  end

  private
    def marks = self.class.marks(@user).where(finished_at: since...before)

    def others = books.where.not(id: finishes.keys).where.not(id: marks.select(:book_id))

    def with_cards(books) = books.preload(:authors, book_authors: :author).with_attached_cover

    def at(date, hour) = @zone.local(date.year, date.month, date.day, hour)

    def evening(date, by_book)
      books = with_cards(Book.where(id: by_book.keys)).index_by(&:id)
      Evening.new(date, by_book.values.sum, by_book.sort_by { |id, seconds| [ -seconds, id ] }.map { |id, _| books.fetch(id) })
    end
end
