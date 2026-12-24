module Api
  module V1
    # The story so far of a book, up to the position of the user (Books::StorySoFar).
    class RecapsController < BaseController
      api_rate_limit to: 20, name: "ask", only: :create

      before_action :set_story

      def show
      end

      def create
        return unprocessable I18n.t("api.errors.assistant_off") unless Setting.reading_assistant?
        return unprocessable I18n.t("api.errors.nothing_to_sum_up") unless @story.askable?

        AssistantRequest.ask(user: Current.user, book: @story.book)
        render :show, status: :accepted
      end

      private
        def set_story
          @story = Books::StorySoFar.new(book: Book.browsable.find(params[:book_id]), user: Current.user)
        end
    end
  end
end
