# Reading statistics of one user over a period, computed from ReadingSession rows. Days and months are
# those of the given time zone, and a session belongs to the day it started. Sessions of several devices
# may overlap: their durations add up.
class ReadingStats
  PERIODS = %w[ week month year all ].freeze
  YEARLY_FROM_MONTHS = 36 # "all" switches from monthly to yearly bars past this span

  DURATION = Arel.sql("strftime('%s', ended_at) - strftime('%s', started_at)")

  Bucket = Data.define(:date, :seconds)

  attr_reader :period

  def initialize(user:, period: "month", zone: Time.zone)
    @user = user
    @period = PERIODS.include?(period.to_s) ? period.to_s : "month"
    @zone = zone
    @today = zone.today
  end

  def seconds = scope.sum(DURATION).to_i

  def pages = scope.sum(:pages_read)

  # A book counts in the period holding the session where its progression first reached ReadStatus::FINISHED_AT.
  def books_finished = finishes.size

  # Consecutive days with reading, ending today (or yesterday while today has none yet).
  def streak
    days = @user.reading_sessions.pluck(:started_at).to_set { |time| time.in_time_zone(@zone).to_date }
    day = days.include?(@today) ? @today : @today - 1
    count = 0
    while days.include?(day)
      count += 1
      day -= 1
    end
    count
  end

  # Zero-filled bars, oldest first: one per day (week, month), per month (year, all) or per year (long "all").
  def buckets
    @buckets ||= begin
      # In Ruby, not SQL: SQLite knows no time zones, and the offset changes with daylight saving.
      totals = Hash.new(0)
      scope.pluck(:started_at, DURATION).each { |time, seconds| totals[time.in_time_zone(@zone).strftime(format)] += seconds.to_i }
      dates.map { |date| Bucket.new(date, totals[date.strftime(format)]) }
    end
  end

  def granularity
    case period
    when "week", "month" then :day
    when "year" then :month
    else first_month_span > YEARLY_FROM_MONTHS ? :year : :month
    end
  end

  # Books read in the period, most time first, with the time in `seconds`.
  def books
    Book.joins(:reading_sessions).merge(scope.reorder(nil)).group("books.id")
      .select("books.*", "SUM(strftime('%s', reading_sessions.ended_at) - strftime('%s', reading_sessions.started_at)) AS seconds").order("seconds DESC", "books.id")
  end

  def books_count = scope.distinct.count(:book_id)

  def empty? = !@user.reading_sessions.exists?

  def since
    @since ||= case period
    when "week" then @zone.local(@today.year, @today.month, @today.day) - 6.days
    when "month" then @zone.local(@today.year, @today.month, @today.day) - 29.days
    when "year" then @zone.local(@today.year, @today.month, 1) - 11.months
    end
  end

  # End of the period, excluded. Nil: up to now.
  def before = nil

  private
    def scope
      @scope ||= since || before ? @user.reading_sessions.where(started_at: since...before) : @user.reading_sessions
    end

    # { book id => start of the session that finished it }, for the books finished in the period.
    def finishes
      @finishes ||= @user.reading_sessions.where(finished: true).group(:book_id).minimum(:started_at)
        .select { |_, time| (since.nil? || time >= since) && (before.nil? || time < before) }
    end

    def format
      { day: "%Y-%m-%d", month: "%Y-%m", year: "%Y" }.fetch(granularity)
    end

    def dates
      first = since&.to_date || first_session_date || @today
      case granularity
      when :day then (first..@today).to_a
      when :month then steps(first.beginning_of_month, :months)
      else steps(first.beginning_of_year, :years)
      end
    end

    def steps(from, unit)
      Enumerator.produce(from) { |date| date.advance(unit => 1) }.take_while { |date| date <= @today }
    end

    def first_session_date
      @user.reading_sessions.minimum(:started_at)&.in_time_zone(@zone)&.to_date
    end

    def first_month_span
      first = first_session_date or return 0
      (@today.year - first.year) * 12 + @today.month - first.month + 1
    end
end
