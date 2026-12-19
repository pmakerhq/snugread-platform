# Saves the current user's reading position, called by the web reader (reading_progress Stimulus controller).
class ProgressesController < ApplicationController
  rate_limit to: 120, within: 1.minute, only: :update, by: -> { Current.user&.id || request.remote_ip },
    with: -> { head :too_many_requests }

  rescue_from ActionDispatch::Http::Parameters::ParseError do
    head :unprocessable_content
  end

  def update
    book = Book.browsable.find(params[:book_id])
    locator = params[:locator]
    locator = locator.to_unsafe_h if locator.is_a?(ActionController::Parameters)
    ReadingProgress.save_for!(user: Current.user, book: book, locator: locator, percentage: params[:percentage],
      device_name: ReadingProgress.device_name_from(request.user_agent))
    head :no_content
  rescue ActiveRecord::RecordInvalid
    head :unprocessable_content
  end
end
