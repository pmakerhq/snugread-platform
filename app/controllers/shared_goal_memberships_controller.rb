# Joining a stopping point, leaving it, or saying no to an invitation.
class SharedGoalMembershipsController < ApplicationController
  include TogetherAnswer

  rate_limit to: 60, within: 1.minute, by: -> { Current.user.id }, with: -> { head :too_many_requests }

  before_action :set_goal

  def update
    SharedGoal.transaction do
      save_name
      @goal.join!(Current.user)
    end
    back_to @goal.book
  rescue ActiveRecord::RecordInvalid => error
    @error = error.record.errors.full_messages.to_sentence
    Current.user.restore_attributes
    @book = @goal.book
    render_together status: :unprocessable_content
  end

  def destroy
    @goal.leave!(Current.user)
    back_to @goal.book
  end

  private
    def set_goal
      @goal = SharedGoal.visible_to(Current.user).find(params[:shared_goal_id])
    end
end
