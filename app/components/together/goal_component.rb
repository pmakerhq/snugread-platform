module Together
  # A stopping point several readers agreed on: how far, who joined and whether each got there, or the invitation.
  # Never where anyone else is. See docs/design-system/components/ReadingTogether.md.
  class GoalComponent < ApplicationComponent
    # percentage: how far the user is, nil when they have not started. show_book: away from the page of the book.
    def initialize(goal:, user:, percentage: nil, show_book: false)
      @goal = goal
      @user = user
      @percentage = percentage
      @show_book = show_book
    end

    private
      attr_reader :goal, :user

      delegate :book, to: :goal

      def member = @member ||= goal.member(user)
      def mine? = goal.user_id == user.id
      def show_book? = @show_book
      def everyone_there? = members.many? && members.all?(&:reached?)
      def book_title = book.title.presence || File.basename(book.relative_path, ".*")

      # The user first.
      def members = @members ||= goal.joined_members.partition { _1.user_id == user.id }.flatten

      def stop
        title = goal.title_for(user)
        if goal.end_of_book? then t("reading_together.goal.up_to_end")
        elsif goal.page then t("reading_together.goal.up_to_page", page: goal.page)
        elsif title then t("reading_together.goal.up_to_chapter", title:)
        else t("reading_together.goal.up_to_percent", percent: percent(goal.percentage))
        end
      end

      # How far that is on the reader's own footer, which shows a share of the book.
      def position
        return t("reading_together.goal.everyone") if everyone_there?
        return t("reading_together.goal.reached") if member.reached?

        at = t("reading_together.goal.you_are_at", percent: percent(@percentage || 0))
        goal.title_for(user) ? "#{t("reading_together.goal.at_percent", percent: percent(goal.percentage))} #{at}" : at
      end

      def percent(share) = (share * 100).round
  end
end
