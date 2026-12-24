# What a reader answered to a SharedGoal, and whether they got to its stopping point. It stays true when they go back or
# start the book again: only leaving forgets it.
# == Schema Information
#
# Table name: shared_goal_members
#
#  id             :integer          not null, primary key
#  reached        :boolean          default(FALSE), not null
#  status         :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  shared_goal_id :integer          not null
#  user_id        :integer          not null
#
# Indexes
#
#  index_shared_goal_members_on_shared_goal_id_and_user_id  (shared_goal_id,user_id) UNIQUE
#  index_shared_goal_members_on_user_id                     (user_id)
#
# Foreign Keys
#
#  shared_goal_id  (shared_goal_id => shared_goals.id) ON DELETE => cascade
#  user_id         (user_id => users.id) ON DELETE => cascade
#
class SharedGoalMember < ApplicationRecord
  belongs_to :shared_goal, inverse_of: :members
  belongs_to :user

  enum :status, { joined: "joined", declined: "declined", removed: "removed" }, validate: true

  validate(if: :joined?) { errors.add(:base, :name_missing) if user&.name.blank? }

  after_commit :announce

  # Called each time the user moved in the book or marked it as read. steps: positions read on the way, that a device could
  # not send (ReadingProgress.save_for!). Those from before the user joined are left out, like the ones already saved.
  def self.catch_up(user:, book:, steps: [])
    joined.where(user:, reached: false).joins(:shared_goal).where(shared_goals: { book_id: book.id }).includes(:shared_goal).find_each do |member|
      goal = member.shared_goal
      there = goal.reached_by?(user) || steps.any? { _1[:read_at] >= member.updated_at && goal.reached_at?(_1[:percentage]) }
      member.update!(reached: true) if there
    end
  end

  private
    # Declining tells nobody.
    def announce
      return unless saved_change_to_status? || saved_change_to_reached?

      told = joined? || status_before_last_save == "joined"
      others = told ? User.active.where(id: self.class.joined.where(shared_goal_id:).select(:user_id)) : []
      ReadingTogether.refresh([ *others, user ].uniq)
    end
end
