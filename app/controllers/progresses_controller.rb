# Saves the current user's reading position, called by the web reader (reading_progress Stimulus controller) and by the
# service worker for what was read offline.
class ProgressesController < ApplicationController
  include OfflineWrites

  rate_limit to: 120, within: 1.minute, only: :update, by: -> { Current.user&.id || request.remote_ip },
    with: -> { head :too_many_requests }

  rescue_from ActionDispatch::Http::Parameters::ParseError, ActiveRecord::RecordInvalid, ClientTimes::Invalid do
    render json: { error: "invalid" }, status: :unprocessable_content
  end

  # Answers with the time the position is known by, and the position of another device it went against, if any.
  def update
    book = Book.browsable.find(params[:book_id])
    locator = params[:locator]
    locator = locator.to_unsafe_h if locator.is_a?(ActionController::Parameters)
    progress = ReadingProgress.save_for!(user: Current.user, book: book, locator: locator, percentage: params[:percentage],
      device_name: ReadingProgress.device_name_from(request.user_agent), **offline_reading_params(book))
    other = progress.other&.then { _1.merge(read_at: _1[:read_at].iso8601(3), percentage: _1[:percentage].to_f) }
    render json: { read_at: progress.read_at.iso8601(3), other: other }
  end
end
