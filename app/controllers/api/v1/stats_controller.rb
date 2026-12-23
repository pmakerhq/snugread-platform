module Api
  module V1
    # The token user's own statistics. Never takes a user id: nobody sees another user's.
    class StatsController < BaseController
      include ReadingCsvSending
      include ReaderTimeZone

      before_action :set_stats, only: %i[ show books ]

      def show
      end

      def books
        @books = paginate_by_offset(@stats.books.preload(book_authors: :author, cover_attachment: :blob))
      end

      def export
        send_reading_csv
      end

      private
        # The web falls back to the default period; a client gets an error instead of figures for another one.
        def set_stats
          return render_invalid(%w[ period ]) if params[:period].present? && ReadingStats::PERIODS.exclude?(params[:period])

          @stats = ReadingStats.new(user: Current.user, period: params[:period])
        end
    end
  end
end
