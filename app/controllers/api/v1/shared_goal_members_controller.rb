module Api
  module V1
    # Who started a SharedGoal can take someone off it.
    class SharedGoalMembersController < BaseController
      def destroy
        goal = Current.user.shared_goals.find(params[:shared_goal_id])
        goal.remove!(goal.members.joined.where.not(user: Current.user).find_by!(user_id: params[:user_id]))
        head :no_content
      end
    end
  end
end
