# Who started a stopping point can take someone off it. They do not see it any more.
class SharedGoalMembersController < ApplicationController
  include TogetherAnswer

  def destroy
    goal = Current.user.shared_goals.find(params[:shared_goal_id])
    goal.remove!(goal.members.joined.where.not(user: Current.user).find_by!(user_id: params[:user_id]))
    back_to goal.book
  end
end
