# The signed-in user's own reading statistics and CSV export. Never takes a user id: nobody sees another user's.
class StatsController < ApplicationController
  include ReadingCsvSending
  include ReaderTimeZone

  def show
    @stats = ReadingStats.new(user: Current.user, period: params[:period])

    respond_to do |format|
      format.html do
        @pagy, @books = pagy(:offset, @stats.books.includes(:authors).with_attached_cover, count: @stats.books_count, limit: 10)
      end
      format.csv { send_reading_csv }
    end
  end
end
