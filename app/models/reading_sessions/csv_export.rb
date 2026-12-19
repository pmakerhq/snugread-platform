require "csv"

module ReadingSessions
  # One CSV row per session of a user, generated batch by batch. Starts with a BOM so spreadsheets read UTF-8.
  class CsvExport
    HEADERS = %w[ date book_title authors started_at ended_at minutes pages_read progress_delta device_name ].freeze
    FORMULA_START = /\A[=+\-@\t\r]/

    def initialize(user, zone: Time.zone)
      @user = user
      @zone = zone
    end

    def each
      return enum_for(:each) unless block_given?

      yield "\uFEFF" + CSV.generate_line(HEADERS)
      @user.reading_sessions.includes(book: :authors).find_each do |session|
        yield CSV.generate_line(row(session))
      end
    end

    private
      def row(session)
        started = session.started_at.in_time_zone(@zone)
        [ started.to_date.iso8601, safe(session.book.title), safe(session.book.authors.map(&:name).join(", ")),
          started.iso8601, session.ended_at.in_time_zone(@zone).iso8601, session.minutes, session.pages_read,
          session.progress_delta.to_s("F"), safe(session.device_name) ]
      end

      # Prefixing keeps a spreadsheet from running a title such as "=HYPERLINK(...)" as a formula.
      def safe(value)
        value.to_s.match?(FORMULA_START) ? "'#{value}" : value
      end
  end
end
