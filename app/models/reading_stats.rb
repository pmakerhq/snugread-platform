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
  def books_finished
    first = @user.reading_sessions.where(finished: true).group(:book_id).minimum(:started_at)
    first.values.count { |time| since.nil? || time >= since }
  end

  # Consecutive days with reading, ending today (or yesterday while today has none yet).
  def streak
    days = @user.reading_sessions.distinct.pluck(Arel.sql(local("%Y-%m-%d"))).to_set
    day = days.include?(@today.iso8601) ? @today : @today - 1
    count = 0
    while days.include?(day.iso8601)
      count += 1
      day -= 1
    end
    count
  end

  # Zero-filled bars, oldest first: one per day (week, month), per month (year, all) or per year (long "all").
  def buckets
    @buckets ||= begin
      totals = scope.group(local(format)).sum(DURATION)
      dates.map { |date| Bucket.new(date, totals.fetch(date.strftime(format), 0).to_i) }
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

  private
    def scope
      @scope ||= since ? @user.reading_sessions.where(started_at: since..) : @user.reading_sessions
    end

    # ponytail: the zone's current UTC offset is applied to every row, so days within an hour of a
    # daylight-saving change can land on the wrong side of midnight. Per-row offsets if it matters.
    def local(pattern)
      "strftime('#{pattern}', started_at, '#{@zone.now.utc_offset} seconds')"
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
