module Together
  # On the home page: the stopping points of the user, and the invitations not answered yet. Nothing when there is none.
  class HomeComponent < ApplicationComponent
    def initialize(goals:, **html_options)
      @goals = goals
      @html_options = html_options
    end

    def render? = ReadingTogether.available?

    private
      def user = Current.user
      def positions = @positions ||= user.reading_progresses.where(book_id: @goals.map(&:book_id)).pluck(:book_id, :percentage).to_h
  end
end
