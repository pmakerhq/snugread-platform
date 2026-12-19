# The signed-in user's own reading statistics and CSV export. Never takes a user id: nobody sees another user's.
class StatsController < ApplicationController
  def show
    @stats = ReadingStats.new(user: Current.user, period: params[:period])

    respond_to do |format|
      format.html do
        @pagy, @books = pagy(:offset, @stats.books.includes(:authors).with_attached_cover, count: @stats.books_count, limit: 10)
      end
      format.csv do
        response.headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(
          disposition: "attachment", filename: "snugread-reading-#{Time.zone.today.iso8601}.csv")
        response.headers["Content-Type"] = "text/csv; charset=utf-8"
        response.headers["Last-Modified"] = Time.current.httpdate
        self.response_body = ReadingSessions::CsvExport.new(Current.user).each
      end
    end
  end
end
