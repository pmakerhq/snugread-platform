module Api
  module V1
    # Stopping points several readers agree on (SharedGoal).
    class SharedGoalsController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 300, name: "read", only: :index
      api_rate_limit to: 60, name: "write", except: :index

      before_action :no_store

      def index
        goals = SharedGoal.visible_to(Current.user).for_display
        goals = goals.where(book_id: params[:book_id].to_s) if params[:book_id].present?
        @goals = paginate(goals)
      end

      def create
        book = Book.browsable.find(params.expect(:book_id))
        @goal = SharedGoal.start!(user: Current.user, book:, **params.permit(:percentage, :page).to_h.symbolize_keys)
        render :show, status: :created
      end

      def destroy
        Current.user.shared_goals.find(params[:id]).destroy!
        head :no_content
      end
    end
  end
end
