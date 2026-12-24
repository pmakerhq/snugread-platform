module Api
  module V1
    # One name: the passages the user has read that mention it, and who that is according to the assistant.
    class CharacterController < BaseController
      DEFAULT_PER_PAGE = 20
      MAX_PER_PAGE = 100

      api_rate_limit to: 20, name: "ask", only: :create

      before_action :set_name

      def show
        @passages = paginate_by_offset(@all)
      end

      def create
        return unprocessable I18n.t("api.errors.assistant_off") unless Setting.reading_assistant?
        return render_error :not_found, "not_found", I18n.t("api.errors.unknown_name") if @all.empty?

        AssistantRequest.ask(user: Current.user, book: @characters.book, name: @name.label)
        show
        render :show, status: :accepted
      end

      private
        def set_name
          @characters = Books::Characters.new(book: Book.browsable.find(params[:book_id]), user: Current.user)
          @name = @characters.find(params.expect(:name).to_s) or return render_invalid([ "name" ])
          @all = @characters.passages(@name.label)
        end

        def per_page = (params[:per_page].presence || DEFAULT_PER_PAGE).to_i.clamp(1, MAX_PER_PAGE)
    end
  end
end
