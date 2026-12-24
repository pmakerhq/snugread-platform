# "Story so far" of the open book: a Turbo Frame of the reader (Books::StorySoFar).
class RecapsController < ApplicationController
  rate_limit to: 20, within: 1.minute, only: :create, by: -> { Current.user&.id || request.remote_ip }

  before_action :set_story

  def show
  end

  # Asks the reading assistant to sum up what was read. The panel waits for the answer.
  def create
    AssistantRequest.ask(user: Current.user, book: @story.book) if @story.askable?
    redirect_to book_recap_path(@story.book), status: :see_other
  end

  private
    def set_story
      @story = Books::StorySoFar.new(book: Book.browsable.find(params[:book_id]), user: Current.user)
    end
end
