module ReadingSessions
  # Turns one successful progress write into reading time: extends the user's latest session of the book
  # when it ended less than GAP ago, starts a new one otherwise. A position read offline arrives late, with its own time
  # (`now`), and can arrive twice when the answer was lost: a time already inside a session of the device changes nothing.
  class Recorder
    GAP = 10.minutes
    MINIMUM_DURATION = 1.minute
    JUMP = 0.2 # larger single moves are a jump (table of contents, slider), not reading
    FIXED_PAGE_FORMATS = %w[ pdf cbz cbr ].freeze

    def self.record(...) = new(...).record

    # previous_percentage / previous_locator: values before the write, nil on the first write for the book.
    def initialize(user:, book:, percentage:, locator:, previous_percentage:, previous_locator:, device_name: nil, now: Time.current)
      @user = user
      @book = book
      @percentage = percentage.to_d
      @locator = locator
      @previous_percentage = previous_percentage&.to_d
      @previous_locator = previous_locator
      @device_name = device_name
      @now = now
    end

    def record
      return if recorded?

      if (session = open_session)
        session.assign_attributes(ended_at: @now, progress_delta: session.progress_delta + delta)
        session.pages_read = pages_for(session)
        session.finished ||= crossed_finish?
        session.save!
      else
        session = @user.reading_sessions.build(book: @book, started_at: @now - MINIMUM_DURATION, ended_at: @now,
          progress_delta: delta, device_name: @device_name, finished: crossed_finish?)
        session.pages_read = pages_for(session)
        session.save!
      end
      session
    end

    private
      def sessions = @user.reading_sessions.where(book: @book)

      def recorded? = sessions.where(device_name: @device_name, started_at: ..@now, ended_at: @now..).exists?

      # A session that ended just before; one that ended after was read on another device meanwhile.
      def open_session = sessions.where(ended_at: (@now - GAP + 0.000001)..@now).order(:ended_at, :id).last

      def raw_delta
        return (@percentage < JUMP ? @percentage : 0) unless @previous_percentage

        @percentage - @previous_percentage
      end

      # The book's progression reaches the finish line for the first time, whatever the size of the move.
      def crossed_finish? = @percentage >= ReadStatus::FINISHED_AT && (@previous_percentage.nil? || @previous_percentage < ReadStatus::FINISHED_AT)

      def jump? = @previous_percentage && raw_delta > JUMP

      # Forward moves only, and never a jump.
      def delta
        @delta ||= jump? ? 0 : [ raw_delta, 0 ].max
      end

      # Fixed-page formats add the page step of this write; reflowable formats derive pages from the
      # session's total progress, so small steps are not rounded away one by one.
      def pages_for(session)
        if @book.format.in?(FIXED_PAGE_FORMATS)
          session.pages_read.to_i + page_step
        else
          (session.progress_delta * @book.page_count.to_i).round
        end
      end

      def page_step
        before = position(@previous_locator)
        after = position(@locator)
        return 0 unless before && after && !jump?

        [ after - before, 0 ].max
      end

      def position(locator)
        value = locator.is_a?(Hash) ? locator.dig("locations", "position") : nil
        value.to_i if value.is_a?(Numeric) || value.to_s.match?(/\A\d+\z/)
      end
  end
end
