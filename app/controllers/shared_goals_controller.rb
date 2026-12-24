# Starting and ending a stopping point (SharedGoal).
class SharedGoalsController < ApplicationController
  include TogetherAnswer

  rate_limit to: 30, within: 1.minute, only: %i[ create destroy ], by: -> { Current.user.id }, with: -> { head :too_many_requests }

  before_action :set_book, except: :destroy

  def new
    prepare_form
  end

  def create
    SharedGoal.transaction do
      save_name
      SharedGoal.start!(user: Current.user, book: @book, percentage: params[:percentage], page: params[:page])
    end
    # The page of the form is no place to go back to.
    redirect_to turbo_frame_request? ? book_reading_together_path(@book) : book_path(@book), status: :see_other
  rescue ActiveRecord::RecordInvalid => error
    @error = error.record.errors.full_messages.to_sentence
    Current.user.restore_attributes
    prepare_form
    render :new, status: :unprocessable_content
  end

  def destroy
    goal = Current.user.shared_goals.find(params[:id])
    goal.destroy!
    back_to goal.book
  end

  private
    def set_book
      @book = Book.browsable.find(params[:book_id])
    end

    def prepare_form
      @stops = SharedGoal::StoppingPoints.new(@book)
      @current = Current.user.shared_goals.find_by(book: @book)
      position = Current.user.reading_progresses.find_by(book: @book)&.percentage.to_f
      # The end of the chapter being read.
      @suggested = @stops.to_a.find { _1.percentage > position } || @stops.to_a.last
    end
end
