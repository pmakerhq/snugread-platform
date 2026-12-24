module Api
  module V1
    # The answer of the user to a SharedGoal: joined, or not.
    class SharedGoalMembershipsController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 60

      before_action :no_store
      before_action :set_goal

      def update
        @goal.join!(Current.user)
        @goal.reload
        render "api/v1/shared_goals/show"
      end

      def destroy
        @goal.leave!(Current.user)
        head :no_content
      end

      private
        def set_goal
          @goal = SharedGoal.visible_to(Current.user).find(params[:shared_goal_id])
        end
    end
  end
end
