# A stopping point several readers of a book agree on (docs/decisions/0010-reading-together.md). Every reader of the
# instance can see it and join. Those who joined see each other's name and whether each got there: a yes or no, never a
# position. A goal never moves: a stopping point that could be moved would find out where someone is, step by step. The
# next one is a new goal, which everyone joins again.
# == Schema Information
#
# Table name: shared_goals
#
#  id         :integer          not null, primary key
#  page       :integer
#  percentage :decimal(5, 4)    not null
#  title      :string
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_shared_goals_on_book_id              (book_id)
#  index_shared_goals_on_user_id_and_book_id  (user_id,book_id) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class SharedGoal < ApplicationRecord
  belongs_to :user # who started it
  belongs_to :book
  has_many :members, -> { order(:id) }, class_name: "SharedGoalMember", inverse_of: :shared_goal # deleted by the database

  validates :percentage, numericality: { greater_than: 0, less_than_or_equal_to: 1 }
  validate -> { errors.add(:base, :demo) if Demo.enabled? }, on: :create

  after_create_commit -> { ReadingTogether.refresh(User.active) }
  after_destroy_commit -> { ReadingTogether.refresh(User.active) }

  # Of an active reader, on a book that opens, and that the user was not removed from.
  scope :visible_to, lambda { |user|
    next none if Demo.enabled?

    joins(:book).merge(Book.browsable).where(user_id: User.active.select(:id))
      .where.not(id: SharedGoalMember.removed.where(user:).select(:shared_goal_id))
  }
  # What the home page shows: joined, or not answered yet.
  scope :pending_for, ->(user) { visible_to(user).where.not(id: SharedGoalMember.declined.where(user:).select(:shared_goal_id)) }
  scope :for_display, -> { preload(:user, members: :user, book: [ :authors, { cover_attachment: :blob } ]).order(:id) }

  # One goal per reader and book: starting another ends the first. Whoever was removed from it stays out.
  def self.start!(user:, book:, percentage: nil, page: nil)
    stops = StoppingPoints.new(book)
    user.with_lock do
      previous = find_by(user:, book:)
      removed = previous ? previous.members.removed.pluck(:user_id) : []
      previous&.destroy!
      create!(user:, book:, **stops.find(percentage:, page:)).tap do |goal|
        goal.join!(user)
        removed.each { goal.members.create!(user_id: _1, status: :removed) }
      end
    end
  end

  # What was read before joining counts. Raises for someone who was removed, as for a goal that does not exist.
  def join!(user)
    with_lock do
      member = members.find_or_initialize_by(user:)
      raise ActiveRecord::RecordNotFound.new(nil, self.class.name) if member.removed?

      member.update!(status: :joined, reached: member.reached? || reached_by?(user))
    end
  end

  # Also the answer to an invitation: who has not joined is not told apart from who said no. The goal ends with the
  # one who started it.
  def leave!(user)
    return destroy! if user_id == user.id

    with_lock do
      member = members.find_or_initialize_by(user:)
      member.update!(status: :declined, reached: false) unless member.removed?
    end
  end

  def remove!(member) = member.update!(status: :removed, reached: false)

  def joined_members = members.select { _1.joined? && _1.user.active? }
  def member(user) = members.find { _1.user_id == user.id && _1.joined? }

  def reached_by?(user)
    progress = user.reading_progresses.find_by(book:)
    (progress && reached_at?(progress.percentage)) || Books::ReadText.new(book:, user:).finished?
  end

  # The end of a book counts from where a book counts as finished: few readers turn the last notes and licenses.
  def reached_at?(position) = position >= [ percentage, ReadStatus::FINISHED_AT ].min

  # A chapter title can tell what happens: only for who chose it, or got there.
  def title_for(user) = (title if user_id == user.id || member(user)&.reached?)

  def end_of_book? = percentage >= 1
end
